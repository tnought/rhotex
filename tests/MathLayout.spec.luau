--!strict
-- tests/MathLayout.spec.luau
-- Layout rules, checked with a fake measureText so results don't depend on fonts or on Studio.

local MathLayout = require("../src/MathLayout")
local MathParser = require("../src/MathParser")
local MathSigns = require("../src/MathSigns")

type Box = MathLayout.Box
type LayoutOptions = MathLayout.LayoutOptions

local passed = 0
local failed = 0
local failures: { string } = {}

local function assertTrue(cond: boolean, message: string)
	if not cond then
		error(message, 2)
	end
end

local function assertEq(actual: any, expected: any, label: string)
	if actual ~= expected then
		error(string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual)), 2)
	end
end

local function runTest(name: string, fn: () -> ())
	local ok, err = pcall(fn :: () -> ...any)
	if ok then
		passed += 1
	else
		failed += 1
		table.insert(failures, string.format("[FAIL] %s -> %s", name, tostring(err)))
	end
end

-- Every character is half its size wide, and a line is as tall as the text size, as in Roblox.
local function fakeMeasure(text: string, _font: MathLayout.FontSpec, fontSize: number): MathLayout.TextMetrics
	return { width = math.ceil((utf8.len(text) or #text) * fontSize / 2), height = fontSize }
end

local function layout(tex: string, options: LayoutOptions?): Box
	local merged: LayoutOptions = if options then table.clone(options) else {}
	merged.measureText = merged.measureText or fakeMeasure
	return MathLayout.layout(MathParser.parse(tex).ast, merged)
end

local function childrenOf(box: Box): { Box }
	return box.children or error("this box has no children", 2)
end

runTest("fonts: resolveFontFace reads a frozen FontSpec and leaves specs alone", function()
	local family = "rbxasset://fonts/families/Merriweather.json"
	local font = MathLayout.resolveFontFace(table.freeze({ family = family }) :: any)
	assertEq(font.Family, family, "family")
	assertEq(font.Weight, Enum.FontWeight.Regular, "default weight")
	assertEq(font.Style, Enum.FontStyle.Normal, "default style")

	local spec: MathLayout.FontSpec = { family = family }
	MathLayout.resolveFontFace(spec)
	assertEq(spec.fontFace, nil, "nothing is written to the spec")

	local custom = Font.new("rbxasset://fonts/families/RobotoMono.json")
	assertEq(MathLayout.resolveFontFace({ family = family, fontFace = custom }), custom, "fontFace wins")
end)

runTest("frac: the rule sits on the middle of + and =", function()
	-- The middle of + and = is a quarter of the text size above the baseline, and Roblox draws it half a pixel lower.
	local box = layout("\\frac{a}{b}", { fontSize = 40 })
	local rule = childrenOf(box)[2]
	assertEq(rule.kind, "Rule", "second child")
	assertEq(box.ascent - (rule.y + rule.ascent / 2), 9.5, "rule centre above the baseline")
end)

runTest("fallback: the text to draw is the text that was measured", function()
	local measured: string? = nil
	local tex = "\\foo{a\n\t b}"
	local box = layout(tex, {
		measureText = function(text: string, font: MathLayout.FontSpec, fontSize: number)
			measured = text
			return fakeMeasure(text, font, fontSize)
		end,
	})
	assertEq(box.kind, "Fallback", "kind")
	assertEq(box.payload.rawTex, tex, "rawTex stays as written")
	assertEq(box.payload.text, "\\foo{a b}", "line breaks and tabs become one space")
	assertEq(measured, box.payload.text, "measured text")
end)

runTest("fallback: measureFallback sizes the box for a custom renderer", function()
	local seen: { any } = {}
	local box = layout("\\foo{x}", {
		fontSize = 20,
		measureFallback = function(rawTex: string, fontSize: number)
			table.insert(seen, rawTex)
			table.insert(seen, fontSize)
			return { width = 50, ascent = 30, descent = 12 }
		end,
	})
	assertEq(seen[1], "\\foo{x}", "receives the TeX")
	assertEq(seen[2], 20, "receives the font size")
	assertEq(box.width, 50, "width")
	assertEq(box.ascent, 30, "ascent")
	assertEq(box.descent, 12, "descent")

	local plain = layout("\\foo{x}")
	local declined = layout("\\foo{x}", {
		measureFallback = function()
			return nil
		end,
	})
	assertTrue(plain.width > 0, "text width")
	assertEq(declined.width, plain.width, "nil keeps the size of the text")
end)

local function height(box: Box): number
	return box.ascent + box.descent
end

local function assertGaps(row: Box, gaps: { number })
	local children = childrenOf(row)
	assertEq(#children, #gaps + 1, "row length")
	assertEq(children[1].x, 0, "leading gap")
	for i, gap in ipairs(gaps) do
		local left = children[i]
		assertEq(children[i + 1].x - left.x - left.width, gap, "gap after child " .. i)
	end
	local last = children[#children]
	assertEq(row.width, last.x + last.width, "row width")
end

local function checkGaps(tex: string, gaps: { number })
	runTest("row: gaps in " .. tex, function()
		assertGaps(layout(tex, { fontSize = 24 }), gaps)
	end)
end

for _, symbol in
	{ "+", "-", "±", "∓", "×", "÷", "·", "*", "∪", "∩", "∘", "∧", "∨", "∖", "∗", "•" }
do
	checkGaps("a" .. symbol .. "b", { 5, 5 })
	checkGaps(symbol .. "x", { 0 })
end

for _, symbol in
	{
		"=",
		"<",
		">",
		"≤",
		"≥",
		"≠",
		"≈",
		"≡",
		"∼",
		"→",
		"←",
		"⇒",
		"⇐",
		"⇔",
		"∈",
		"∉",
		"⊂",
		"⊆",
		"⊃",
		"⊇",
		"∋",
		"∣",
		"∥",
		"⊥",
		"≅",
		"≃",
		"∝",
		"≪",
		"≫",
		"↔",
		"↑",
		"↓",
		"∴",
		"∵",
		":",
	}
do
	checkGaps("a" .. symbol .. "b", { 5, 5 })
	checkGaps(symbol .. "x", { 5 })
end

checkGaps("(-1)", { 0, 0, 0 })
checkGaps("(a)-b", { 0, 0, 5, 5 })
checkGaps("[-x]", { 0, 0, 0 })
checkGaps("\\{-x\\}", { 0, 0, 0 })
checkGaps("a=-b", { 5, 5, 0 })
checkGaps("a+-b", { 5, 5, 0 })
checkGaps("a++-b", { 5, 5, 5, 5 })
checkGaps("\\sin-x", { 3, 0 })
checkGaps("a,-b", { 0, 3, 0 })
checkGaps("x+", { 0 })
checkGaps("x+=y", { 0, 5, 5 })
checkGaps("x+)", { 0, 0 })
checkGaps("x+,y", { 0, 0, 3 })
checkGaps("(==)", { 0, 0, 0 })
checkGaps("a=,=b", { 5, 0, 3, 5 })
checkGaps("a;b", { 0, 3 })
checkGaps("1{,}000", { 0, 0 })
checkGaps("\\sin(x)", { 0, 0, 0 })
checkGaps("2\\sin x", { 3, 3 })
checkGaps("\\sin\\cos x", { 3, 3 })
checkGaps("\\sin^2 x", { 3 })
checkGaps("a+^2b", { 5, 5 })
checkGaps("a=^2b", { 5, 5 })
checkGaps("\\frac12\\sin\\foo{z}", { 3, 3 })
checkGaps("x(2)", { 0, 0, 0 })
checkGaps("a\\operatorname{+}b", { 3, 3 })
for _, close in { ")", "]", "\\}", "!", "?" } do
	checkGaps("=" .. close .. "\\sin", { 0, 3 })
end

-- A bracket on its own gives its own side, which tells a sign from an operator. \left...\right is TeX's "inner".
checkGaps("\\lfloor-x\\rfloor-y", { 0, 0, 0, 5, 5 })
checkGaps("\\lvert-x\\rvert-y", { 0, 0, 0, 5, 5 })
checkGaps("\\vert-x", { 5, 5 })
checkGaps("\\bigl(-x\\bigr)-y", { 0, 0, 0, 5, 5 })
checkGaps("a\\bigm|b", { 5, 5 })
checkGaps("a\\big|b", { 0, 0 })
checkGaps("2\\left(x\\right)+\\left(y\\right)^2z", { 3, 5, 5, 3 })

checkGaps("2\\sum x", { 3, 3 })
checkGaps("\\sum-x", { 3, 0 })
checkGaps("a=\\int(b)", { 5, 5, 0, 0, 0 })
checkGaps("{\\sum}x", { 0 })

checkGaps("2\\begin{pmatrix}1\\end{pmatrix}x", { 3, 3 })
checkGaps("2\\begin{matrix}1\\end{matrix}x", { 0, 0 })
checkGaps("2\\binom nk x", { 0, 0 })

checkGaps("a\\,+b", { 0, 5, 5 })
checkGaps("\\quad-x", { 0, 0 })
checkGaps("x+\\quad =", { 0, 0, 5 })
checkGaps("a+\\text{}", { 0, 0 })
checkGaps("\\sin\\,(", { 0, 0 })

for _, dots in { "\\cdots ", "\\ldots ", "\\dots ", "\\ddots ", "…" } do
	checkGaps("a" .. dots .. "b", { 3, 3 })
end

-- TeX's whole table of gaps: one line for each left neighbour, one character for each right one. "w" is a wide gap
-- and "t" a thin one, "T" is a thin one that stays in scripts, and "*" marks the pairs in which "+" is no operator.
local neighbours = { "a", "\\sin ", "+", "=", "(", ")", ",", "\\cdots " }
local spacing =
	{ ".Tww...t", "TT*w...t", "ww**w**w", "ww*.w..w", "..*.....", ".Tww...t", "tt*ttttt", "tTwwt.tt" }
for i, left in ipairs(neighbours) do
	runTest("row: TeX's gaps after " .. left, function()
		local function gapInside(row: Box): number
			local children = childrenOf(row)
			return children[3].x - children[2].x - children[2].width
		end
		for j, right in ipairs(neighbours) do
			local gap = string.sub(spacing[i], j, j)
			if gap ~= "*" then
				-- The letters at the ends make "+" an operator.
				local tex = "a" .. left .. right .. "a"
				local script = childrenOf(layout("x^{" .. tex .. "}"))[2]
				assertEq(gapInside(layout(tex)), if gap == "." then 0 elseif gap == "w" then 5 else 3, tex)
				assertEq(gapInside(script), if gap == "T" then 2 else 0, tex .. " in a script")
			end
		end
	end)
end

runTest("row: an explicit space adds its measured width to the binary gap", function()
	local row = layout("a\\,+b")
	local children = childrenOf(row)
	assertEq(children[3].x - children[1].width, 12 + 5, "space and gap")
end)

runTest("row: thin and wide gaps are at least two pixels", function()
	assertGaps(layout("2\\sin x+y", { fontSize = 5 }), { 2, 2, 2, 2 })
end)

runTest("script: a negative exponent has no gap", function()
	assertGaps(childrenOf(layout("x^{-1}"))[2], { 0 })
end)

for _, marker in { "^", "_" } do
	runTest("script: only operator gaps remain in " .. marker, function()
		local script = layout("x" .. marker .. "{a+b=c,d\\sin\\cos x)\\sin}")
		assertGaps(childrenOf(script)[2], { 0, 0, 0, 0, 0, 0, 2, 2, 2, 0, 2 })
	end)
end

runTest("script: spacing stays compact through a fraction and nested group", function()
	local fraction = childrenOf(layout("x^{\\frac{{a+b}=c}{a,b}}"))[2]
	local parts = childrenOf(fraction)
	assertGaps(parts[1], { 0, 0 })
	assertGaps(childrenOf(parts[1])[1], { 0, 0 })
	assertGaps(parts[3], { 0, 0 })
end)

runTest("script: the base and surrounding row keep normal spacing", function()
	local row = layout("{a+b}^2=c")
	assertGaps(childrenOf(childrenOf(row)[1])[1], { 5, 5 })
	assertGaps(row, { 5, 5 })
end)

runTest("script: a nested script base keeps compact spacing", function()
	local inner = childrenOf(layout("x^{{a+b}_2}"))[2]
	assertGaps(childrenOf(inner)[1], { 0, 0 })
end)

runTest("size: round the requested size before measuring and spacing", function()
	local row = layout("x+y", { fontSize = 22.5 })
	assertEq(childrenOf(row)[1].payload.fontSize, 23, "rounded size")
	assertEq(childrenOf(row)[1].width, 12, "glyph width")
	assertGaps(row, { 5, 5 })
end)

runTest("size: cap both glyphs and gaps at size 100", function()
	local row = layout("2\\sin x+y", { fontSize = 150 })
	assertEq(childrenOf(row)[1].payload.fontSize, 100, "size")
	assertGaps(row, { 14, 14, 20, 20 })
end)

runTest("size: the smallest requested size is one", function()
	assertEq(layout("x", { fontSize = 0 }).payload.fontSize, 1, "size")
end)

runTest("size: a script cannot grow to a minimum larger than its base", function()
	assertEq(childrenOf(layout("x^2", { fontSize = 6 }))[2].payload.fontSize, 6, "script size")
end)

runTest("size: scales above one cannot enlarge a fraction or its scripts", function()
	local frac = layout("\\frac{x^2}{y}", { fracScale = 2, scriptScale = 2 })
	local script = childrenOf(childrenOf(frac)[1])
	assertEq(script[1].payload.fontSize, 24, "base size")
	assertEq(script[2].payload.fontSize, 24, "script size")
end)

runTest("size: nested scripts round at each step and stop at the minimum", function()
	local outer = childrenOf(layout("x^{a^{b^c}}", { minFontSize = 11 }))[2]
	local inner = childrenOf(outer)[2]
	assertEq(childrenOf(outer)[1].payload.fontSize, 17, "first script")
	assertEq(childrenOf(inner)[1].payload.fontSize, 12, "second script")
	assertEq(childrenOf(inner)[2].payload.fontSize, 11, "third script")
end)

runTest("size: NaN and infinity count as left out", function()
	local tex = "x^2+\\frac{a}{b_1}"
	local plain = layout(tex)
	local function assertSame(box: Box, expected: Box)
		for _, field in { "x", "y", "width", "ascent", "descent" } do
			assertEq((box :: any)[field], (expected :: any)[field], field)
		end
		for i, child in ipairs(box.children or {}) do
			assertSame(child, childrenOf(expected)[i])
		end
	end
	for _, accident in { 0 / 0, math.huge, -math.huge } do
		local options: LayoutOptions = {
			fontSize = accident,
			minFontSize = accident,
			fracScale = accident,
			scriptScale = accident,
			ascentRatio = accident,
			mathAxisRatio = accident,
		}
		assertSame(layout(tex, options), plain)
	end
end)

local serif = "rbxasset://fonts/families/Merriweather.json"
local guru = "rbxasset://fonts/families/Guru.json"
local fira = "rbxassetid://12187374954" -- Fira Sans
local mono = "rbxasset://fonts/families/RobotoMono.json"
local regular: MathLayout.FontSpec = { family = serif }

local function countingCache()
	local calls = 0
	local measure, clear = MathLayout.newCachedMeasure(function(_text: string, _font: Font, size: number)
		calls += 1
		return { width = 9, height = size }
	end)
	return measure, clear, function()
		return calls
	end
end

runTest("cache: equivalent resolved fonts share a measurement", function()
	local measure, _, calls = countingCache()
	measure("x", regular, 24)
	local metrics = measure("x", { family = mono, fontFace = Font.new(serif) }, 24)
	assertEq(calls(), 1, "calls")
	assertEq(metrics.width, 9, "cached width")
	assertEq(metrics.height, 24, "cached height")
end)

runTest("cache: distinguish family, weight and style on the resolved face", function()
	local measure, _, calls = countingCache()
	measure("x", regular, 24)
	measure("x", { family = serif, fontFace = Font.new(mono) }, 24)
	measure("x", { family = serif, fontFace = Font.new(serif, Enum.FontWeight.Bold) }, 24)
	measure(
		"x",
		{ family = serif, fontFace = Font.new(serif, Enum.FontWeight.Regular, Enum.FontStyle.Italic) },
		24
	)
	assertEq(calls(), 4, "distinct faces")
end)

runTest("cache: pass the resolved font, size and text to the measurement", function()
	local face = Font.new(mono)
	local measure = MathLayout.newCachedMeasure(function(text: string, font: Font, size: number)
		assertEq(font, face, "font")
		assertEq(text, " a ", "text")
		assertEq(size, 19, "size")
		return { width = 33, height = 21 }
	end)
	local metrics = measure(" a ", { family = serif, fontFace = face }, 19)
	assertEq(metrics.width, 33, "width")
	assertEq(metrics.height, 21, "height")
end)

runTest("cache: distinguish text and size", function()
	local measure, _, calls = countingCache()
	measure("x", regular, 24)
	measure("x ", regular, 24)
	measure("x", regular, 25)
	assertEq(calls(), 3, "calls")
end)

runTest("cache: empty text needs no measurement", function()
	local measure, _, calls = countingCache()
	local metrics = measure("", regular, 21)
	assertEq(calls(), 0, "calls")
	assertEq(metrics.width, 0, "width")
	assertEq(metrics.height, 21, "height")
end)

runTest("cache: estimate by Unicode character and retry after a failure", function()
	local calls = 0
	local measure = MathLayout.newCachedMeasure(function()
		calls += 1
		if calls == 1 then
			return nil
		end
		return { width = 15, height = 24 }
	end)
	local estimate = measure("α→", regular, 24)
	assertEq(estimate.width, 27, "estimated width")
	assertEq(estimate.height, 24, "estimated height")
	assertEq(measure("α→", regular, 24).width, 15, "retry")
	assertEq(measure("α→", regular, 24).width, 15, "cached result")
	assertEq(calls, 2, "calls")
end)

runTest("cache: a width that may change is used once and measured again", function()
	-- What Roblox does with a sign the font lacks: a wrong width until the stand-in font is there.
	local widths = { 35, 35, 26 }
	local calls = 0
	local measure = MathLayout.newCachedMeasure(function(_text: string, _font: Font, size: number)
		calls += 1
		return { width = widths[calls], height = size }
	end, function()
		return calls < 3
	end)
	for _, width in { 35, 35, 26, 26, 26 } do
		assertEq(measure("ш", regular, 48).width, width, "width")
	end
	assertEq(calls, 3, "remembered as soon as it's final")
end)

runTest("cache: only signs that a font is known to hold are final", function()
	local function mayNeedStandIn(text: string, family: string): boolean
		return MathLayout.mayNeedStandIn(text, Font.new(family))
	end
	for _, family in { serif, guru, mono } do
		assertEq(mayNeedStandIn("x + 12", family), false, "plain letters in " .. family)
		assertEq(mayNeedStandIn("日本", family), true, "a script that none of them has")
		assertEq(mayNeedStandIn("a\255", family), false, "a stray byte is no sign")
	end
	assertEq(mayNeedStandIn("σ", guru), false, "Greek in Guru")
	assertEq(mayNeedStandIn("σ", serif), true, "Greek in Merriweather")
	assertEq(mayNeedStandIn("−", serif), false, "minus in Merriweather")
	assertEq(mayNeedStandIn("−", mono), true, "a font nobody has looked into")
	assertEq(mayNeedStandIn("−σ", serif), true, "one unknown sign is enough")
	local rounded = MathSigns.signs["∈"].marks[1].face.family
	assertEq(mayNeedStandIn("∈", rounded), false, "a sign in the font that was chosen for it")
	assertEq(mayNeedStandIn("σ", rounded), true, "another one in that font")
	for _, letter in utf8.codes("αβγδϵεζηθϑικλμνξπρστυϕφχψω") do
		assertEq(mayNeedStandIn(utf8.char(letter), fira), false, "Greek in the font for it")
	end
end)

runTest("cache: an exact 55-pixel estimate stays at 55", function()
	local measure = MathLayout.newCachedMeasure(function()
		return nil
	end)
	assertEq(measure("x", regular, 100).width, 55, "estimated width")
end)

runTest("cache: estimate invalid UTF-8 by byte length", function()
	local measure = MathLayout.newCachedMeasure(function()
		return nil
	end)
	assertEq(measure("α\255", regular, 20).width, 33, "three bytes")
end)

runTest("cache: clearing forces a new measurement", function()
	local measure, clear, calls = countingCache()
	measure("x", regular, 24)
	clear()
	measure("x", regular, 24)
	assertEq(calls(), 2, "calls")
end)

runTest("cache: keep 4096 entries until inserting the next one", function()
	local measure, _, calls = countingCache()
	for i = 1, 4096 do
		measure(tostring(i), regular, 24)
	end
	measure("1", regular, 24)
	assertEq(calls(), 4096, "first still cached")
	measure("next", regular, 24)
	measure("next", regular, 24)
	assertEq(calls(), 4097, "new entry retained")
	measure("4096", regular, 24)
	assertEq(calls(), 4098, "old entries cleared")
end)

local function checkGlyph(tex: string, text: string, style: MathParser.GlyphStyle, width: number)
	runTest("text: metrics and payload for " .. style, function()
		local fonts: { [string]: MathLayout.FontSpec } = {
			normal = { family = serif },
			italic = { family = serif, style = Enum.FontStyle.Italic },
			op = { family = mono },
		}
		local box = layout(
			tex,
			{ fontSize = 21, fonts = { normal = fonts.normal, italic = fonts.italic, op = fonts.op } }
		)
		assertEq(box.kind, "Text", "kind")
		assertEq(box.width, width, "width")
		assertEq(box.ascent, 16, "ascent")
		assertEq(box.descent, 5, "descent")
		assertEq(box.payload.text, text, "text")
		assertEq(box.payload.style, style, "style")
		assertEq(box.payload.font, fonts[style], "font")
		assertEq(box.payload.fontSize, 21, "size")
	end)
end

checkGlyph("12", "12", "normal", 21)
checkGlyph("x", "x", "italic", 11)
checkGlyph("\\sin", "sin", "op", 32)

runTest("fonts: the default font of each kind of text", function()
	local expectedFonts: { [string]: { string } } = {
		["x"] = { serif, "Light", "Italic" },
		["\\sin"] = { serif, "Light", "Normal" },
		["\\text{ab}"] = { serif, "Light", "Normal" },
		["12"] = { guru, "Regular", "Normal" },
		["1.5"] = { guru, "Regular", "Normal" },
		["\\alpha"] = { fira, "Light", "Italic" },
		["\\foo"] = { mono, "Regular", "Normal" },
	}
	for tex, expected in expectedFonts do
		local font = MathLayout.resolveFontFace(layout(tex).payload.font)
		assertEq(font.Family, expected[1], tex .. " family")
		assertEq(font.Weight.Name, expected[2], tex .. " weight")
		assertEq(font.Style.Name, expected[3], tex .. " style")
	end
end)

runTest("fonts: each kind of text can have a font of its own", function()
	local normal: MathLayout.FontSpec = { family = serif }
	local own: MathLayout.FontSpec = { family = mono }
	local function fontOf(tex: string, fonts: any): MathLayout.FontSpec
		local box = layout(tex, { fonts = fonts })
		return box.payload.font or childrenOf(box)[1].payload.font
	end
	assertEq(fontOf("\\foo", { mono = own }), own, "mono")
	assertEq(fontOf("1", { digit = own, normal = normal }), own, "digit")
	assertEq(fontOf("1", { normal = normal }), normal, "numbers follow the normal font")
	assertEq(fontOf("\\alpha", { symbol = own }), own, "symbol")
	assertEq(fontOf("\\alpha", { normal = normal, italic = normal }).family, fira, "most fonts have no Greek")
	assertEq(fontOf("\\mathrm{\\mu m}", nil).family, guru, "Greek stands upright in a unit")
	assertEq(fontOf("\\text{μ}", nil).family, guru, "and in a word")
end)

local function faceOf(label: Box): string
	local font = MathLayout.resolveFontFace(label.payload.font)
	return `{font.Family} {font.Weight.Name} {font.Style.Name}`
end

-- The font of each sign. Then the left, right, top and bottom of its ink in LaTeX at letters as large as ours, and its
-- width with the room around it, as shares of the text size. Greek capitals are as wide as their own font has them. The
-- last four numbers are the sides of the ink in a label of size 1. All of it was read from the fonts, not from MathSigns.
type SignFacts = { face: string, signs: { [string]: { number } } }
local signFacts: { SignFacts } = {
	{
		face = "rbxassetid://12187374765 Regular Normal", -- Playfair Display
		signs = {
			["+"] = { 0.048, 0.625, 0.538, -0.037, 0.673, 0.032, 0.408, 0.357, 0.733 },
			["−"] = { 0.073, 0.601, 0.267, 0.233, 0.673, 0.055, 0.431, 0.534, 0.557 },
			["="] = { 0.048, 0.625, 0.351, 0.149, 0.673, 0.055, 0.431, 0.482, 0.609 },
			["<"] = { 0.072, 0.601, 0.501, -0.001, 0.673, 0.023, 0.401, 0.375, 0.716 },
			[">"] = { 0.072, 0.601, 0.501, -0.001, 0.673, 0.056, 0.433, 0.375, 0.716 },
			["÷"] = { 0.048, 0.624, 0.498, 0.002, 0.673, 0.055, 0.431, 0.396, 0.695 },
			["·"] = { 0.068, 0.172, 0.305, 0.198, 0.241, 0.051, 0.147, 0.563, 0.659 },
			["•"] = { 0.048, 0.384, 0.418, 0.081, 0.433, 0.059, 0.272, 0.503, 0.716 },
			["≤"] = { 0.072, 0.601, 0.584, -0.086, 0.673, 0.032, 0.418, 0.375, 0.812 },
			["≥"] = { 0.072, 0.601, 0.584, -0.086, 0.673, 0.047, 0.433, 0.375, 0.812 },
			["≠"] = { 0.047, 0.626, 0.51, -0.01, 0.673, 0.053, 0.428, 0.377, 0.714 },
		},
	},
	{
		face = "rbxasset://fonts/families/SourceSansPro.json Light Normal",
		signs = {
			["×"] = { 0.127, 0.545, 0.459, 0.041, 0.673, 0.041, 0.34, 0.365, 0.675 },
			["∘"] = { 0.048, 0.384, 0.418, 0.081, 0.433, 0.033, 0.215, 0.239, 0.427 },
			["∖"] = { 0.048, 0.384, 0.683, -0.183, 0.433, 0.004, 0.278, 0.218, 0.91 },
			["∼"] = { 0.048, 0.625, 0.351, 0.149, 0.673, 0.032, 0.348, 0.469, 0.571 },
			["∣"] = { 0.103, 0.138, 0.683, -0.182, 0.241, 0.076, 0.104, 0.186, 0.982 },
			["…"] = { 0.068, 0.946, 0.106, 0, 1.014, 0.083, 0.687, 0.72, 0.792 },
			["⋯"] = { 0.068, 0.946, 0.305, 0.198, 1.014, 0.083, 0.687, 0.72, 0.792 },
		},
	},
	{
		face = "rbxassetid://12187371324 SemiBold Normal", -- Quicksand
		signs = {
			["∗"] = { 0.055, 0.376, 0.436, 0.064, 0.433, 0.026, 0.252, 0.238, 0.49 },
		},
	},
	{
		face = "rbxassetid://12187365364 ExtraLight Normal", -- Inter
		signs = {
			["≈"] = { 0.048, 0.625, 0.452, 0.081, 0.673, 0.074, 0.458, 0.435, 0.696 },
		},
	},
	{
		face = "rbxassetid://12188570269 Light Normal", -- M PLUS Rounded 1c
		signs = {
			["≡"] = { 0.048, 0.625, 0.435, 0.065, 0.673, 0.063, 0.444, 0.399, 0.659 },
			["≃"] = { 0.048, 0.625, 0.435, 0.065, 0.673, 0.065, 0.446, 0.418, 0.618 },
			["≅"] = { 0.048, 0.625, 0.543, 0.053, 0.673, 0.063, 0.444, 0.354, 0.669 },
			["∝"] = { 0.048, 0.625, 0.416, 0.024, 0.673, 0.029, 0.453, 0.411, 0.687 },
			["∥"] = { 0.114, 0.318, 0.683, -0.183, 0.433, 0.086, 0.255, 0.178, 0.872 },
			["⊥"] = { 0.048, 0.626, 0.612, 0.034, 0.673, 0.053, 0.544, 0.232, 0.724 },
			["∀"] = { 0, 0.481, 0.601, -0.019, 0.481, 0.024, 0.422, 0.232, 0.724 },
			["∃"] = { 0.048, 0.433, 0.601, 0, 0.481, 0.053, 0.331, 0.232, 0.724 },
			["∈"] = { 0.073, 0.505, 0.501, -0.001, 0.577, 0.029, 0.363, 0.385, 0.712 },
			["∉"] = { 0.052, 0.525, 0.595, -0.057, 0.577, 0.029, 0.363, 0.305, 0.766 },
			["∋"] = { 0.072, 0.504, 0.501, -0.001, 0.577, 0.049, 0.383, 0.385, 0.712 },
			["⊂"] = { 0.073, 0.601, 0.501, -0.001, 0.673, 0.029, 0.417, 0.385, 0.712 },
			["⊃"] = { 0.072, 0.6, 0.501, -0.001, 0.673, 0.049, 0.437, 0.385, 0.712 },
			["⊆"] = { 0.073, 0.601, 0.584, -0.086, 0.673, 0.063, 0.451, 0.302, 0.753 },
			["⊇"] = { 0.072, 0.6, 0.584, -0.086, 0.673, 0.063, 0.451, 0.302, 0.753 },
			["∪"] = { 0.048, 0.529, 0.551, 0.015, 0.577, 0.053, 0.38, 0.347, 0.737 },
			["∩"] = { 0.048, 0.529, 0.551, 0.015, 0.577, 0.053, 0.38, 0.333, 0.724 },
			["∅"] = { 0.034, 0.398, 0.668, -0.068, 0.433, 0.016, 0.405, 0.223, 0.733 },
			["¬"] = { 0.048, 0.529, 0.342, 0.111, 0.577, 0.042, 0.375, 0.439, 0.618 },
		},
	},
	{
		face = "rbxassetid://12187368093 Regular Normal", -- Noto Serif TC
		signs = {
			["∴"] = { 0.02, 0.556, 0.441, -0.037, 0.577, 0.118, 0.578, 0.328, 0.763 },
			["∵"] = { 0.02, 0.556, 0.441, -0.037, 0.577, 0.118, 0.578, 0.326, 0.762 },
			["→"] = { 0.048, 0.817, 0.476, 0.024, 0.865, 0.028, 0.672, 0.37, 0.704 },
			["←"] = { 0.048, 0.817, 0.476, 0.024, 0.865, 0.024, 0.668, 0.37, 0.704 },
			["↔"] = { 0.048, 0.817, 0.476, 0.024, 0.865, 0.025, 0.671, 0.37, 0.704 },
			["↑"] = { 0.015, 0.418, 0.639, -0.133, 0.433, 0.181, 0.515, 0.213, 0.857 },
			["↓"] = { 0.015, 0.418, 0.634, -0.139, 0.433, 0.181, 0.515, 0.216, 0.86 },
			["⇒"] = { 0.048, 0.817, 0.488, 0.013, 0.865, 0.028, 0.681, 0.322, 0.768 },
			["⇐"] = { 0.048, 0.817, 0.488, 0.013, 0.865, 0.015, 0.668, 0.322, 0.768 },
			["⇔"] = { 0.029, 0.836, 0.489, 0.012, 0.865, 0.015, 0.681, 0.322, 0.768 },
			["∇"] = { 0.04, 0.68, 0.591, -0.029, 0.721, 0.126, 0.569, 0.28, 0.804 },
			["ℏ"] = { 0.042, 0.48, 0.601, -0.01, 0.467, 0.18, 0.533, 0.234, 0.812 },
			["∠"] = { 0.048, 0.577, 0.6, 0, 0.625, 0.062, 0.626, 0.3, 0.785 },
			["△"] = { 0.051, 0.717, 0.621, 0, 0.769, 0.021, 0.675, 0.226, 0.793 },
			["Γ"] = { 0.022, 0.444, 0.591, 0, 0.481, 0.036, 0.399, 0.294, 0.801 },
			["Θ"] = { 0.048, 0.582, 0.605, -0.013, 0.63, 0.038, 0.496, 0.282, 0.812 },
			["Λ"] = { 0.028, 0.598, 0.597, 0, 0.626, 0.003, 0.492, 0.289, 0.801 },
			["Ξ"] = { 0.036, 0.483, 0.591, 0, 0.52, 0.03, 0.413, 0.294, 0.801 },
			["Π"] = { 0.022, 0.621, 0.591, 0, 0.643, 0.036, 0.55, 0.294, 0.801 },
			["Σ"] = { 0.047, 0.479, 0.591, 0, 0.527, 0.017, 0.388, 0.294, 0.801 },
			["Φ"] = { 0.048, 0.604, 0.602, -0.008, 0.653, 0.029, 0.506, 0.285, 0.808 },
			["Ψ"] = { 0.048, 0.707, 0.591, 0, 0.755, 0.003, 0.569, 0.294, 0.801 },
		},
	},
	{
		face = "rbxassetid://12187364147 Light Normal", -- IBM Plex Sans JP
		signs = {
			["∧"] = { 0.048, 0.529, 0.551, 0.015, 0.577, 0.124, 0.543, 0.224, 0.687 },
			["∨"] = { 0.048, 0.529, 0.551, 0.015, 0.577, 0.124, 0.543, 0.221, 0.683 },
		},
	},
	{
		face = "rbxasset://fonts/families/Merriweather.json Light Italic",
		signs = {
			["∞"] = { 0.048, 0.817, 0.383, -0.01, 0.865, 0.068, 0.678, 0.394, 0.692 },
		},
	},
	{
		face = "rbxasset://fonts/families/SourceSansPro.json Regular Italic",
		signs = {
			["∂"] = { 0.036, 0.49, 0.619, -0.019, 0.508, 0.018, 0.395, 0.252, 0.792 },
			["ℓ"] = { 0.006, 0.344, 0.61, -0.017, 0.361, 0.006, 0.347, 0.21, 0.792 },
		},
	},
	{
		face = "rbxasset://fonts/families/Merriweather.json Light Normal",
		signs = {
			["Δ"] = { 0.04, 0.613, 0.589, 0, 0.653, 0.057, 0.63, 0.194, 0.783 },
			["Ω"] = { 0.038, 0.69, 0.598, 0, 0.729, 0.05, 0.702, 0.185, 0.783 },
		},
	},
}
local drawnAs: { [string]: string } = {
	["∘"] = "°",
	["∖"] = "\\",
	["∼"] = "~",
	["∣"] = "|",
	["∥"] = "‖",
	["⋯"] = "…",
	["∗"] = "*",
}
local isChecked: { [string]: boolean } = {}
for _, facts in signFacts do
	for sign, fact in facts.signs do
		isChecked[sign] = true
		runTest("signs: " .. sign .. " is as large as LaTeX's and in the same place", function()
			local left, right, top, bottom, width, inkLeft, inkRight, inkTop, inkBottom = table.unpack(fact)
			local diagonal = math.sqrt((right - left) ^ 2 + (top - bottom) ^ 2)
			local inkDiagonal = math.sqrt((inkRight - inkLeft) ^ 2 + (inkBottom - inkTop) ^ 2)
			for size = 4, 100 do
				local box = layout(sign, { fontSize = size })
				local label = childrenOf(box)[1]
				assertEq(box.kind, "Group", "kind")
				assertEq(box.payload.text, sign, "the sign it stands for")
				assertEq(label.payload.text, drawnAs[sign] or sign, "text")
				assertEq(faceOf(label), facts.face, "face")
				local drawn = label.payload.fontSize
				local function checkNear(actual: number, expected: number, what: string)
					local off = actual - expected
					assertTrue(math.abs(off) <= 1, string.format("%s at %d is off by %.2f", what, size, off))
				end
				checkNear(box.width, width * size, "width")
				checkNear(inkDiagonal * drawn, diagonal * size, "size")
				checkNear(label.x + (inkLeft + inkRight) / 2 * drawn, box.width / 2, "middle of its room")
				local middle = box.ascent - label.y - (inkTop + inkBottom) / 2 * drawn
				checkNear(middle, (top + bottom) / 2 * size, "height of its middle")
			end
		end)
	end
end

runTest("signs: none is missing from the facts", function()
	for sign in MathSigns.signs do
		local isMadeOfOthers = string.find("± ∓ ≪ ≫", sign, 1, true) ~= nil
		assertTrue(isMadeOfOthers or isChecked[sign] or sign == "*", sign .. " has no row in signFacts")
	end
	assertEq(MathSigns.signs["*"], MathSigns.signs["∗"], "a typed star is the same as \\ast")
end)

runTest("signs: a line with one is no taller than without it", function()
	for sign in MathSigns.signs do
		for _, size in { 1, 9, 24, 77, 100 } do
			local plain, box = layout("x", { fontSize = size }), layout(sign, { fontSize = size })
			assertEq(box.ascent, plain.ascent, sign .. " ascent at " .. size)
			assertEq(box.descent, plain.descent, sign .. " descent at " .. size)
			assertTrue(box.width >= 1, sign .. " has a width at " .. size)
		end
	end
end)

runTest("signs: capitals stand on the line and are as tall as the letters", function()
	local top, bottom = 0.294, 0.801 -- of Σ, read from the font
	for size = 8, 100 do
		local box = layout("\\Sigma", { fontSize = size })
		local label = childrenOf(box)[1]
		local drawn = label.payload.fontSize
		assertTrue(math.abs(label.y + bottom * drawn - box.ascent) <= 1, "on the line at " .. size)
		assertTrue(math.abs((bottom - top) * drawn - 0.591 * size) <= 1, "height at " .. size)
	end
end)

runTest("signs: those in the middle of the line follow mathAxisRatio, and letters don't", function()
	local function rise(sign: string, ratio: number): number
		local label = childrenOf(layout(sign, { fontSize = 50, mathAxisRatio = ratio }))[1]
		return -label.y
	end
	for _, sign in { "+", "=", "∈", "→" } do
		assertEq(rise(sign, 0.35) - rise(sign, 0.25), 5, sign)
	end
	for _, sign in { "∀", "∂", "Σ", "∞" } do
		assertEq(rise(sign, 0.35), rise(sign, 0.25), sign)
	end
end)

runTest("signs: a plus that stands on a minus, or hangs from it, is as large as LaTeX's", function()
	-- Left, right, top, bottom and width, as in signFacts. The plus is as large as the whole sign.
	local latex: { [string]: { number } } = {
		["±"] = { 0.048, 0.625, 0.609, 0.034, 0.673 },
		["∓"] = { 0.048, 0.625, 0.466, -0.11, 0.673 },
	}
	for sign, fact in latex do
		for size = 4, 100 do
			local box = layout(sign, { fontSize = size })
			local function checkNear(actual: number, expected: number, what: string)
				local off = actual - expected
				assertTrue(
					math.abs(off) <= 1,
					string.format("%s %s at %d is off by %.2f", sign, what, size, off)
				)
			end
			checkNear(box.width, fact[5] * size, "width")
			local text = ""
			local inks: { { number } } = {}
			for i, part in childrenOf(box) do
				text ..= part.payload.text
				local ink, drawn = signFacts[1].signs[part.payload.text], part.payload.fontSize
				local line = box.ascent - part.y
				inks[i] = {
					part.x + ink[6] * drawn,
					part.x + ink[7] * drawn,
					line - ink[8] * drawn,
					line - ink[9] * drawn,
				}
			end
			assertEq(text, "+−", sign .. " parts")
			local plus, minus = inks[1], inks[2]
			for i, side in { "left", "right", "top", "bottom" } do
				checkNear(plus[i], fact[i] * size, side)
			end
			checkNear(minus[1], fact[1] * size, "left of the minus")
			checkNear(minus[2], fact[2] * size, "right of the minus")
			local meeting = if sign == "±" then 4 else 3
			checkNear(minus[meeting], plus[meeting], "end of the plus at the minus")
		end
	end
end)

runTest("signs: much less is less-than twice, together as wide as LaTeX's", function()
	local halves: { [string]: string } = { ["≪"] = "<", ["≫"] = ">" }
	for sign, half in halves do
		for _, size in { 10, 30, 100 } do
			local box = layout(sign, { fontSize = size })
			local one = childrenOf(layout(half, { fontSize = size }))[1]
			local parts = childrenOf(box)
			assertEq(#parts, 2, sign .. " parts")
			for _, part in parts do
				assertEq(part.payload.text, half, sign .. " character")
				assertEq(part.payload.fontSize, one.payload.fontSize, sign .. " size")
				assertEq(part.y, one.y, sign .. " level")
			end
			local ink = 0.378 * one.payload.fontSize -- as wide as the font draws one
			local both = parts[2].x - parts[1].x + ink
			assertTrue(math.abs(both - 0.769 * size) <= 1 + 0.03 * size, sign .. " width at " .. size)
			assertTrue(math.abs(box.width - 0.865 * size) <= 1, sign .. " room at " .. size)
		end
	end
end)

runTest("signs: fonts of the caller's own draw them as text", function()
	local own: MathLayout.FontSpec = { family = mono }
	for _, tex in { "\\equiv", "\\in", "\\Rightarrow", "\\Sigma", "\\nabla" } do
		assertEq(layout(tex, { fonts = { symbol = own } }).payload.font, own, tex)
		assertEq(
			layout(tex, { fonts = { normal = own } }).kind,
			"Group",
			tex .. " beside letters of their own"
		)
	end
	for _, tex in { "+", "=", "<", "*", "\\pm", "\\leq", "\\to", "\\infty" } do
		assertEq(layout(tex, { fonts = { normal = own } }).payload.font, own, tex)
		assertEq(
			layout(tex, { fonts = { symbol = own } }).kind,
			"Group",
			tex .. " beside symbols of their own"
		)
	end
	local subset = childrenOf(layout("\\subseteq", { fonts = { symbol = own } }))
	assertEq(subset[1].payload.font, own, "composed from a symbol")
	assertEq(subset[1].payload.text, "⊂", "the part of it")
	assertEq(
		childrenOf(layout("\\ll", { fonts = { normal = own } }))[1].payload.font,
		own,
		"composed from letters"
	)
end)

runTest("signs: in a word, they are in the font of the word", function()
	local parts = childrenOf(layout("\\text{2+2}"))
	assertEq(parts[2].payload.text, "+", "text")
	assertEq(parts[2].payload.font.family, serif, "font")
end)

runTest("signs: no text is measured at more than 100, which is as large as Roblox draws it", function()
	local largest = 0
	local box = layout("\\sim", {
		fontSize = 80,
		measureText = function(text: string, font: MathLayout.FontSpec, fontSize: number)
			largest = math.max(largest, fontSize)
			return fakeMeasure(text, font, fontSize)
		end,
	})
	local label = childrenOf(box)[1]
	assertEq(largest, 100, "measured")
	assertEq(label.payload.fontSize, 147, "drawn")
	assertEq(label.width, 74, "width, enlarged")
	assertEq(height(label), 147, "height, enlarged")
end)

local function drawnRuns(box: Box): string
	if box.kind == "Text" then
		return box.payload.text
	end
	local runs = {}
	for _, child in ipairs(childrenOf(box)) do
		table.insert(runs, child.payload.text)
	end
	return table.concat(runs, "|")
end

local labels: { [string]: string } = {
	["\\text{Level 25}"] = "Level |25",
	["\\mathrm{CO2}"] = "CO|2",
	["\\mathrm{\\mu m}"] = "μ|m",
	["\\text{v1.5, ok.}"] = "v|1.5|, ok.",
	["\\text{10,640.}"] = "10,640.",
	["\\text{no digits, none}"] = "no digits, none",
	["\\text{12\255}"] = "12|\255",
}
for tex, runs in labels do
	runTest("text: labels of " .. tex, function()
		local box = layout(tex)
		assertEq(drawnRuns(box), runs, "runs")
		local children: { Box } = box.children or {}
		local right = 0
		for i, child in ipairs(children) do
			assertEq(child.x, right, "left edge of run " .. i)
			assertEq(child.y + child.ascent, box.ascent, "baseline of run " .. i)
			right += child.width
		end
		assertTrue(right == 0 or right == box.width, "the runs fill the word")
	end)
end

runTest("text: a lone sign in \\text or \\mathrm is spaced like a letter, as in LaTeX", function()
	for _, sign in { ":", "+", "=", "(", ",", "×" } do
		local tight = layout("a{" .. sign .. "}b").width
		assertTrue(layout("a" .. sign .. "b").width > tight or sign == "(", sign .. " has a gap of its own")
		assertEq(layout("a\\text{" .. sign .. "}b").width, tight, "\\text{" .. sign .. "}")
		assertEq(layout("a\\mathrm{" .. sign .. "}b").width, tight, "\\mathrm{" .. sign .. "}")
	end
end)

runTest("text: a word stays one label when its numbers share its font", function()
	assertEq(drawnRuns(layout("\\text{Level 25}", { fonts = { normal = regular } })), "Level 25", "runs")
end)

-- Only the font files can tell whether the lists are right.
runTest("fonts: every symbol command's sign is on the list of the font it's drawn in", function()
	local function check(box: Box, name: string)
		if box.kind == "Text" then
			local font = MathLayout.resolveFontFace(box.payload.font)
			assertEq(MathLayout.mayNeedStandIn(box.payload.text, font), false, "\\" .. name)
		end
		for _, child in ipairs(box.children or {}) do
			check(child, name)
		end
	end
	for name in MathParser.symbols do
		check(layout("\\" .. name), name)
	end
end)

runTest("text: composed signs take up one line and keep their place in the row", function()
	local composed = { "\\cdots", "\\vdots", "\\ddots", "\\subseteq", "\\supseteq", "\\ll", "\\gg" }
	local own: MathLayout.Fonts = { normal = regular, symbol = { family = guru } }
	for _, tex in composed do
		local box = layout(tex, { fontSize = 50, fonts = own })
		assertEq(box.kind, "Group", tex .. " kind")
		assertEq(box.ascent, 39, tex .. " ascent")
		assertEq(box.descent, 11, tex .. " descent")
		for i, child in ipairs(childrenOf(box)) do
			assertTrue(child.x >= 0 and child.x + child.width <= box.width, tex .. " part " .. i)
		end
	end
	local unmeasured = childrenOf(layout("\\subseteq", {
		fonts = own,
		measureText = function()
			return { width = 0, height = 0 }
		end,
	}))
	assertTrue(unmeasured[2].width > 0, "the line of \\subseteq always has a width")
	local dots = childrenOf(layout("\\ddots", { fontSize = 50 }))
	assertTrue(dots[1].x < dots[2].x and dots[2].x < dots[3].x, "to the right")
	assertTrue(dots[1].y < dots[2].y and dots[2].y < dots[3].y, "and down")
end)

-- The label of the first prime in a box, and how far its top is from the top of that box.
local function findPrime(box: Box): (Box?, number)
	if box.payload.text == "'" then
		return box, 0
	end
	for _, child in ipairs(box.children or {}) do
		local label, y = findPrime(child)
		if label then
			return label, y + child.y
		end
	end
	return nil, 0
end

runTest("prime: as large as the text, and a line with one is no taller", function()
	for _, size in { 14, 24, 50 } do
		local plain, primed = layout("f(x)", { fontSize = size }), layout("f'(x)", { fontSize = size })
		assertEq(primed.ascent, plain.ascent, "ascent at " .. size)
		assertEq(primed.descent, plain.descent, "descent at " .. size)
		local label = findPrime(primed)
		assertTrue(label ~= nil and math.abs(label.payload.fontSize - size) <= 1, "text size at " .. size)
	end
end)

runTest("prime: its ink is where LaTeX has it, above the line and beside the letter", function()
	local inkLeft, inkRight, inkTop, inkBottom = 0.099, 0.202, 0.127, 0.407 -- in a label of size 1, from the font
	local left, right, top, bottom = 0.018, 0.159, 0.697, 0.382 -- LaTeX's, from the end of the x and from the line
	for size = 12, 100 do -- below that, scripts don't get smaller with the text
		local box = layout("x'", { fontSize = size })
		local letter, prime = childrenOf(box)[1], childrenOf(box)[2]
		local label = childrenOf(prime)[1]
		assertEq(faceOf(label), faceOf(letter), "leans like the letter")
		local drawn = label.payload.fontSize
		local across = prime.x + label.x + (inkLeft + inkRight) / 2 * drawn - letter.width
		local up = box.ascent - prime.y - label.y - (inkTop + inkBottom) / 2 * drawn
		assertTrue(math.abs(across - (left + right) / 2 * size) <= 1.5 + 0.03 * size, "across at " .. size)
		assertTrue(math.abs(up - (top + bottom) / 2 * size) <= 1.5 + 0.01 * size, "up at " .. size)
	end
end)

runTest("prime: a subscript stands under it, where it is without the prime", function()
	local plain, primed = childrenOf(layout("f_1")), childrenOf(layout("f'_1"))
	assertEq(primed[3].x, plain[2].x, "x")
	assertEq(primed[3].y, plain[2].y, "y")
	assertTrue(primed[2].x < primed[3].x + primed[3].width, "above each other")
end)

runTest("prime: at the top of a tall bracket", function()
	local box = layout("\\left( \\frac{\\frac{a}{b}}{\\frac{c}{d}} \\right)'", { fontSize = 50 })
	local _, y = findPrime(box)
	assertTrue(math.abs(y) <= 4, "level with its top")
end)

runTest("prime: as far above a sum as another limit", function()
	local other, primed = childrenOf(layout("\\sum^n")), childrenOf(layout("\\sum'"))
	local function gap(boxes: { Box }): number
		return boxes[1].y - (boxes[2].y + boxes[2].ascent)
	end
	assertTrue(math.abs(gap(primed) - gap(other)) <= 1, "from its baseline to the sign")
end)

runTest("text: ascentRatio places the baseline of text, shown source and an empty row", function()
	for _, tex in { "x", "\\foo", "" } do
		local box = layout(tex, { fontSize = 20, ascentRatio = 0.6 })
		assertEq(box.ascent, 12, "ascent of '" .. tex .. "'")
		assertEq(box.descent, 8, "descent of '" .. tex .. "'")
	end
end)

runTest("fraction: the bar is level with the signs beside it", function()
	-- Roblox moves a line of text down to the next row of pixels, which is half a pixel on average.
	for size = 4, 100 do
		local box = layout("\\frac{a}{b}", { fontSize = size })
		local bar = childrenOf(box)[2]
		local middle = box.ascent - bar.y - height(bar) / 2
		assertTrue(math.abs(middle - (size * 0.25 - 0.5)) <= 0.5, "at size " .. size .. ": " .. middle)
	end
end)

runTest("row: text, fraction and script share a baseline", function()
	local row = layout("x\\frac{a}{b}y^2")
	for i, box in ipairs(childrenOf(row)) do
		assertEq(box.y + box.ascent, row.ascent, "baseline of child " .. i)
	end
end)

runTest("row: an empty row reserves one line", function()
	local box = layout("", { fontSize = 27 })
	assertEq(height(box), 27, "height")
	assertEq(box.width, 0, "width")
end)

runTest("frac: both arguments are centred", function()
	local frac = layout("\\frac{123}{4}")
	local parts = childrenOf(frac)
	for _, index in { 1, 3 } do
		local box = parts[index]
		assertTrue(math.abs(box.x + box.width / 2 - frac.width / 2) <= 0.5, "centre of child " .. index)
	end
end)

local function checkFractionMargins(size: number, gap: number, pad: number)
	runTest("frac: the rule keeps its width with equal side margins at size " .. size, function()
		local frac = layout("\\frac{a}{bc}", { fontSize = size })
		local parts = childrenOf(frac)
		local rule = parts[2]
		assertEq(rule.x, gap, "left margin")
		assertEq(frac.width - rule.x - rule.width, gap, "right margin")
		assertEq(rule.width, math.max(parts[1].width, parts[3].width) + 2 * pad, "rule width")
	end)
end

checkFractionMargins(12, 2, 2)
checkFractionMargins(46, 5, 6)

runTest("frac: payload.ruleY matches the rule's position", function()
	local frac = layout("\\frac{a}{b}")
	assertEq(frac.payload.ruleY, childrenOf(frac)[2].y, "ruleY")
end)

runTest("frac: the bar is as thick as in LaTeX, and at least a pixel", function()
	-- 0.04 of LaTeX's size. At the same height of capitals, that size is 0.8654 of ours.
	for size, thickness in { [8] = 1, [24] = 1, [43] = 1, [44] = 2, [72] = 2, [73] = 3, [100] = 3 } do
		assertEq(thickness, math.max(1, math.round(0.04 * 0.8654 * size)), "LaTeX's at size " .. size)
		local bar = childrenOf(layout("\\frac{a}{b}", { fontSize = size }))[2]
		assertEq(height(bar), thickness, "height at size " .. size)
		assertEq(bar.payload.thickness, thickness, "payload at size " .. size)
	end
end)

runTest("frac: neither argument touches the rule", function()
	local parts = childrenOf(layout("\\frac{x^2}{y_3}"))
	local num, rule, den = parts[1], parts[2], parts[3]
	assertTrue(num.y + height(num) < rule.y, "numerator above rule")
	assertTrue(rule.y + height(rule) < den.y, "denominator below rule")
end)

local function assertAxis(frac: Box, size: number)
	local rule = childrenOf(frac)[2]
	local axis = frac.ascent - math.round(0.25 * size)
	assertTrue(math.abs(rule.y + height(rule) / 2 - axis) <= 0.5, "math axis at size " .. size)
end

runTest("frac: each nested rule is on its own math axis", function()
	local outer = layout("\\frac{1}{1 + \\frac{1}{2}}")
	local inner = childrenOf(childrenOf(outer)[3])[3]
	assertAxis(outer, 24)
	assertAxis(inner, 20)
end)

runTest("frac: mathAxisRatio sets the height of the rule", function()
	local frac = layout("\\frac{a}{b}", { fontSize = 40, mathAxisRatio = 0.4 })
	local rule = childrenOf(frac)[2]
	assertEq(frac.ascent - (rule.y + rule.ascent / 2), 15.5, "rule centre above the baseline")
end)

runTest("frac: successive arguments shrink to the minimum", function()
	local frac = layout("\\frac{1}{\\frac{2}{\\frac{3}{\\frac{4}{5}}}}", { minFontSize = 16 })
	for _, size in { 20, 17, 16, 16 } do
		local parts = childrenOf(frac)
		assertEq(parts[1].payload.fontSize, size, "numerator size")
		frac = parts[3]
	end
	assertEq(frac.payload.fontSize, 16, "last denominator size")
end)

runTest("script: a taller base raises the superscript baseline", function()
	local function rise(tex: string): number
		local parts = childrenOf(layout(tex))
		local base, sup = parts[1], parts[2]
		return base.y + base.ascent - (sup.y + sup.ascent)
	end
	assertTrue(rise("{\\frac{a}{b}}^2") > rise("x^2"), "rise above a fraction")
end)

runTest("script: a deeper base lowers the subscript baseline", function()
	local function drop(tex: string): number
		local parts = childrenOf(layout(tex))
		local base, sub = parts[1], parts[2]
		return sub.y + sub.ascent - (base.y + base.ascent)
	end
	assertTrue(drop("{\\frac{a}{b}}_2") > drop("x_2"), "drop below a fraction")
end)

runTest("script: a letter that leans shifts only its superscript, and others shift neither", function()
	local shifts: { [string]: number } =
		{ ["W^2_3"] = 2, ["x^2_3"] = 1, ["1^2_3"] = 1, ["\\text{W}^2_3"] = 1 }
	for tex, shift in shifts do
		local parts = childrenOf(layout(tex))
		assertEq(parts[2].x - parts[1].width, shift, "superscript in " .. tex)
		assertEq(parts[3].x - parts[1].width, 1, "subscript in " .. tex)
	end
end)

runTest("script: scripts keep a minimum distance from the baseline of a flat base", function()
	local function flatBase(text: string, font: MathLayout.FontSpec, size: number): MathLayout.TextMetrics
		return if text == "-" or text == "−"
			then { width = 9, height = 1 }
			else fakeMeasure(text, font, size)
	end
	local function drop(tex: string): number
		local parts = childrenOf(layout(tex, { fontSize = 100, measureText = flatBase }))
		return parts[2].y + parts[2].ascent - (parts[1].y + parts[1].ascent)
	end
	assertEq(drop("-^2"), -42, "superscript")
	assertEq(drop("-_2"), 24, "subscript")
end)

for _, tex in { "x^2_3", "x^{\\frac{a}{b}}_{\\frac{c}{d}}" } do
	runTest("script: minimum vertical gap in " .. tex, function()
		local parts = childrenOf(layout(tex, { fontSize = 36 }))
		local sup, sub = parts[2], parts[3]
		assertTrue(sup.y + height(sup) + 4 <= sub.y, "four pixels between scripts")
	end)
end

runTest("fallback: unsupported commands sit on the row baseline", function()
	local row = layout("\\frac12\\foo{z}")
	local fallback = childrenOf(row)[2]
	assertEq(fallback.kind, "Fallback", "kind")
	assertEq(fallback.y + fallback.ascent, row.ascent, "fallback baseline")
end)

-- The parts of a root, by what they are.
local function rootParts(root: Box): { index: Box?, sign: Box, bar: Box, body: Box }
	local parts = childrenOf(root)
	local first = if #parts == 4 then 2 else 1
	assertEq(#parts, first + 2, "part count")
	assertEq(parts[first].kind, "Path", "sign")
	assertEq(parts[first + 1].kind, "Rule", "bar")
	return {
		index = if first == 2 then parts[1] else nil,
		sign = parts[first],
		bar = parts[first + 1],
		body = parts[first + 2],
	}
end

for _, tex in { "\\sqrt{x}", "\\sqrt{\\frac{a}{b}}", "\\sqrt[3]{x}", "\\sqrt[n+100]{x}", "\\sqrt{}" } do
	for _, size in { 8, 14, 24, 48, 100 } do
		runTest(`root: sign, bar and content of {tex} at size {size}`, function()
			local root = layout(tex, { fontSize = size })
			local parts = rootParts(root)
			local sign, bar, body = parts.sign, parts.bar, parts.body
			assertEq(sign.y, bar.y, "the sign ends at the bar")
			assertTrue(bar.x <= sign.x + sign.width, "no gap between sign and bar")
			assertTrue(sign.x + sign.width <= body.x, "the content is beside the sign")
			assertTrue(bar.y + height(bar) < body.y, "the content is under the bar")
			assertTrue(bar.x + bar.width > body.x + body.width, "the bar covers the content")
			assertEq(bar.x + bar.width, root.width, "right edge")
			assertEq(sign.y + height(sign), height(root), "the sign reaches the bottom")
			assertEq(body.y + body.ascent, root.ascent, "baseline")
			assertEq(bar.ascent, sign.payload.lines[1].thickness, "one thickness")
			local fraction = childrenOf(layout("\\frac{a}{b}", { fontSize = size }))
			assertEq(bar.ascent, fraction[2].ascent, "as thick as a fraction's rule")
		end)
	end
end

runTest("lineThickness: one share for bars and roots, and at least a pixel", function()
	for _, case in { { 0.06, 64, 4 }, { 0.06, 8, 1 }, { 0.1, 48, 5 }, { 0, 48, 1 }, { 0 / 0, 48, 2 } } do
		local share, size, thickness = case[1], case[2], case[3]
		local options: LayoutOptions = { fontSize = size, lineThickness = share }
		local root = rootParts(layout("\\sqrt{x}", options))
		local label = ` at {share} of {size}`
		assertEq(height(childrenOf(layout("\\frac{a}{b}", options))[2]), thickness, "fraction bar" .. label)
		assertEq(height(root.bar), thickness, "bar of a root" .. label)
		assertEq(root.sign.payload.lines[1].thickness, thickness, "root sign" .. label)
	end
end)

runTest("lineThickness: signs made of thin lines get thicker with the bars, and letters don't", function()
	local function checkStroke(tex: string, options: LayoutOptions, expected: number?)
		local box = layout(tex, options)
		for _, label in ipairs(box.children or ({ box } :: { Box })) do
			local stroke: number? = label.payload.stroke
			if stroke == nil or expected == nil then
				assertEq(stroke, expected, tex)
			else
				assertTrue(math.abs(stroke - expected) < 0.001, string.format("%s: %f", tex, stroke))
			end
		end
	end
	local thick: LayoutOptions = { fontSize = 50, lineThickness = 0.0546 }
	for _, tex in
		{ "+", "-", "=", "\\pm", "\\ll", "\\in", "\\Rightarrow", "\\forall", "\\angle", "\\ldots", "\\cdots" }
	do
		checkStroke(tex, thick, 0.5) -- on both sides of a line
		checkStroke(tex, { fontSize = 50 }, nil)
		checkStroke(tex, { fontSize = 50, lineThickness = 0.01 }, nil)
	end
	for _, tex in { "x", "2", "(", "\\sigma", "\\Sigma", "\\partial", "\\infty", "\\nabla", "\\sum" } do
		checkStroke(tex, thick, nil)
	end
	thick.fonts = { normal = { family = mono } }
	checkStroke("=", thick, nil) -- as heavy as the caller's font is
end)

runTest("root: an index sits left of the content and moves the root if it needs room", function()
	local plain = layout("\\sqrt{x}", { fontSize = 40 })
	local cube = layout("\\sqrt[3]{x}", { fontSize = 40 })
	local long = layout("\\sqrt[n+100]{x}", { fontSize = 40 })
	local tall = layout("\\sqrt[\\frac{1}{\\frac{2}{3}}]{x}", { fontSize = 40 })
	assertEq(cube.width, plain.width, "one digit needs no room")
	assertEq(height(cube), height(plain), "nor height")
	assertTrue(long.width > plain.width, "a long one moves the root right")
	assertTrue(height(tall) > height(plain), "a tall one moves it down")
	assertEq(tall.descent, plain.descent, "but not off the baseline")
	for _, root in { cube, long, tall } do
		local parts = rootParts(root)
		local index = parts.index :: Box
		assertTrue(index.x >= 0 and index.y >= 0, "inside the group")
		assertTrue(index.x + index.width <= parts.body.x, "left of the content")
		assertTrue(index.y + height(index) < parts.sign.y + height(parts.sign), "above the foot of the sign")
	end
	assertEq((rootParts(cube).index :: Box).payload.fontSize, 22, "index size")
end)

runTest("root: a fraction inside gets a sign as tall as itself", function()
	local short = rootParts(layout("\\sqrt{x}")).sign
	local tall = rootParts(layout("\\sqrt{\\frac{a}{b}}")).sign
	assertEq(height(tall) - height(short), height(layout("\\frac{a}{b}")) - 24, "extra height")
	assertEq(tall.width, short.width, "same width")
	for _, sign in { short, tall } do
		for _, line in ipairs(sign.payload.lines) do
			for i, point in ipairs(line.points) do
				assertTrue(point.x >= 0 and point.x <= sign.width, "x of point " .. i)
				assertTrue(point.y >= 0 and point.y <= height(sign), "y of point " .. i)
			end
		end
	end
end)

runTest("root: the sign has LaTeX's proportions, with a heavier stroke going down", function()
	-- In LaTeX the sign is 0.833 wide, the stroke that goes down 0.09 thick, and the others 0.04. At the same height of
	-- capitals, LaTeX's size is 0.8654 of ours.
	for _, size in { 8, 14, 24, 40, 100 } do
		for _, tex in { "\\sqrt{x}", "\\sqrt{\\frac{a}{b}}" } do
			local label = tex .. " at size " .. size
			local sign = rootParts(layout(tex, { fontSize = size })).sign
			assertEq(sign.width, math.round(0.833 * 0.8654 * size), "width of " .. label)
			assertEq(#sign.payload.lines, 2, "lines of " .. label)
			local thin, heavy = sign.payload.lines[1], sign.payload.lines[2]
			local wanted = math.max(thin.thickness, 0.09 * 0.8654 * size)
			assertTrue(math.abs(heavy.thickness - wanted) <= 0.001 * size, "heavy stroke of " .. label)
			local hook, foot = thin.points[2], thin.points[3]
			for i, point in ipairs(heavy.points) do
				local share = (point.y - hook.y) / (foot.y - hook.y)
				local x = hook.x + (foot.x - hook.x) * share
				assertTrue(share >= 0 and share <= 1, `end {i} between hook and foot in {label}`)
				assertTrue(math.abs(point.x - x) <= 0.02 * size, `end {i} on the thin line in {label}`)
			end
		end
	end
end)

runTest("root: there is less room under the bar in a line of text than in a formula of its own", function()
	local gaps: { [string]: number } = { ["\\sqrt{x}"] = 6, ["\\textstyle\\sqrt{x}"] = 3 }
	for tex, gap in gaps do
		local root = layout(tex, { fontSize = 100 })
		if tex ~= "\\sqrt{x}" then
			root = childrenOf(root)[1]
		end
		local bar, content = childrenOf(root)[2], childrenOf(root)[3]
		assertEq(content.y - bar.y - height(bar), gap, tex)
	end
end)

runTest("root: an index ends just before the long stroke, however tall the root is", function()
	for _, tex in { "\\sqrt[3]{x}", "\\sqrt[n+100]{x}", "\\sqrt[n]{\\frac{1}{1 + \\frac{1}{x}}}" } do
		for _, size in { 14, 24, 40, 100 } do
			local parts = rootParts(layout(tex, { fontSize = size }))
			local index, sign = parts.index :: Box, parts.sign
			local foot, tip = sign.payload.lines[1].points[3], sign.payload.lines[1].points[4]
			local share = (foot.y - (index.y + height(index) - sign.y)) / (foot.y - tip.y)
			local stroke = sign.x + foot.x + (tip.x - foot.x) * share
			local gap = stroke - index.x - index.width
			assertTrue(gap >= 0.02 * size - 0.001 and gap <= 0.02 * size + 1, `{tex} at size {size}: {gap}`)
		end
	end
end)

runTest("root: a tree made by hand needs no source", function()
	local root: MathParser.AstNode =
		{ kind = "Sqrt", body = { kind = "Glyph", text = "x", style = "italic" } }
	assertEq(MathLayout.layout(root, { measureText = fakeMeasure }).width, layout("\\sqrt{x}").width, "width")
end)

local function glyph(text: string): MathParser.AstNode
	return { kind = "Glyph", text = text, style = "italic" }
end

-- Calls `check` for a box and everything in it, with the position of its top left corner.
local function visit(box: Box, check: (box: Box, x: number, y: number) -> (), x: number?, y: number?)
	local left, top = (x or 0) + box.x, (y or 0) + box.y
	check(box, left, top)
	for _, child in ipairs(box.children or {}) do
		visit(child, check, left, top)
	end
end

-- What is drawn of a box: how far it reaches, and that none of it is empty.
local function inkOf(box: Box): { left: number, right: number, top: number, bottom: number }
	local ink = { left = math.huge, right = -math.huge, top = math.huge, bottom = -math.huge }
	visit(box, function(part, x, y)
		if part.kind == "Group" then
			return
		end
		assertTrue(part.width >= 1 and height(part) >= 1, part.kind .. " has a size")
		ink.left, ink.right = math.min(ink.left, x), math.max(ink.right, x + part.width)
		ink.top, ink.bottom = math.min(ink.top, y), math.max(ink.bottom, y + height(part))
		local lines: { any } = part.payload.lines or {}
		for _, line in ipairs(lines) do
			for i, point in ipairs(line.points) do
				assertTrue(point.x >= 0 and point.x <= part.width, "x of point " .. i)
				assertTrue(point.y >= 0 and point.y <= height(part), "y of point " .. i)
			end
		end
	end)
	return ink
end

local brackets = { "(", ")", "[", "]", "{", "}", "|", "‖", "⟨", "⟩", "⌊", "⌋", "⌈", "⌉", "/" }
for _, symbol in brackets do
	runTest("bracket: " .. symbol .. " is centred on the axis at every size and height", function()
		for size = 1, 100 do
			for _, scale in { 1.2, 1.8, 2.4, 3, 9 } do
				local node: MathParser.AstNode =
					{ kind = "Bracket", symbol = symbol, size = scale, side = "open" }
				local box = MathLayout.layout(node, { fontSize = size, measureText = fakeMeasure })
				local ink = inkOf(box)
				local label = symbol .. " at size " .. size .. " times " .. scale
				if size > 2 then -- below that, 1.2 is no more than a line of text
					local middle = (ink.top + ink.bottom) / 2
					assertTrue(
						math.abs(box.ascent - middle - math.round(size / 4)) <= 0.5,
						label .. " centre"
					)
					assertEq(ink.bottom - ink.top, math.round(size * scale * 0.95), label .. " height")
				end
				assertTrue(ink.left >= 0 and ink.right <= box.width, label .. " width")
			end
		end
	end)
end

runTest("bracket: content no taller than a line gets the font's own bracket", function()
	for _, symbol in { "(", ")", "[", "]", "{", "}", "|", "‖", "/" } do
		local parts = childrenOf(MathLayout.layout({
			kind = "Delim",
			left = symbol,
			right = "",
			body = glyph("x"),
		}, { measureText = fakeMeasure }))
		assertEq(parts[1].kind, "Text", symbol)
		assertEq(parts[1].payload.text, symbol, symbol)
	end
	assertEq(layout("\\left(x\\right)").width, layout("(x)").width, "as wide as typed brackets")
	assertEq(height(layout("\\left(x\\right)")), height(layout("(x)")), "and as tall")
end)

runTest("bracket: signs that no font has are drawn at the size of the text", function()
	for _, tex in { "\\lfloor", "\\rfloor", "\\lceil", "\\rceil", "\\langle", "\\rangle" } do
		local box = layout(tex, { fontSize = 40 })
		visit(box, function(part)
			assertTrue(part.kind ~= "Text" and part.kind ~= "Fallback", tex .. " is drawn")
		end)
		assertEq(height(box), 38, tex .. " height")
	end
end)

runTest("bracket: tall content gets brackets that nearly reach its ends", function()
	for _, size in { 12, 24, 48, 100 } do
		local box = layout("\\left( x + \\frac{\\frac{a}{b}}{c} \\right]", { fontSize = size })
		local parts = childrenOf(box)
		local left, body, right = parts[1], parts[2], parts[3]
		assertEq(#parts, 3, "parts")
		assertEq(height(left), height(right), "both are as tall")
		assertEq(left.y, right.y, "at the same height")
		assertEq(body.y + body.ascent, box.ascent, "the content keeps its baseline")
		local axis = math.round(size / 4)
		local reach = math.max(body.ascent - axis, body.descent + axis)
		assertTrue(math.abs(2 * reach - height(left) - 0.2 * size) <= 1, "a fifth of an em shorter")
		assertTrue(body.x >= inkOf(left).right + 2, "room at the left")
		assertTrue(inkOf(right).left >= body.x + body.width + 2, "room at the right")
	end
end)

runTest("bracket: \\middle is as tall as the outer two", function()
	local parts = childrenOf(layout("\\left\\{ x \\middle| \\frac{a}{b} \\middle/ y \\right\\}"))
	assertEq(#parts, 7, "three bodies between four brackets")
	for _, i in { 3, 5, 7 } do
		assertEq(height(parts[i]), height(parts[1]), "height of bracket " .. i)
	end
end)

runTest("bracket: a dot draws nothing and takes no room", function()
	local box = layout("\\left. \\frac{a}{b} \\right|")
	local parts = childrenOf(box)
	assertEq(#parts, 2, "content and one bracket")
	assertEq(parts[1].x, 0, "no space for the missing one")
	assertEq(layout("\\big.").width, 0, "on its own")
end)

runTest("bracket: a character without a shape is drawn as text", function()
	local ast = MathParser.parse("\\left( \\frac{a}{b} \\right)").ast :: MathParser.DelimNode
	ast.left = "!"
	local parts = childrenOf(MathLayout.layout(ast, { measureText = fakeMeasure }))
	assertEq(parts[1].kind, "Text", "kind")
	assertEq(parts[1].payload.text, "!", "text")
end)

runTest("text: every drawn character can be read from the boxes, in reading order", function()
	local function drawnText(box: Box): string
		local text = box.payload.text or ""
		-- A group with a text stands for that character, and its children are the parts it's drawn with.
		for _, child in ipairs(if text == "" then box.children or {} else {}) do
			text ..= drawnText(child)
		end
		return text
	end
	local tex = "\\left\\lfloor \\frac{a}{b} \\middle\\| \\frac{c}{d} \\right\\} \\sqrt{e} \\bigl( f \\bigr]"
	assertEq(drawnText(layout(tex)), "⌊ab‖cd}√e(f]", "brackets")
	local signs = "a' \\pm b \\sim \\iint c \\subseteq \\ddots \\oint"
	assertEq(drawnText(layout(signs)), "a′±b∼∬c⊆⋱∮", "signs")
	local own: MathLayout.Fonts = { normal = regular, symbol = regular }
	assertEq(
		drawnText(layout(signs, { fonts = own })),
		"a′±b∼∬c⊆⋱∮",
		"signs in the caller's fonts"
	)
end)

runTest("bracket: boxes measured as nothing still have lines of some size", function()
	local function zero()
		return { width = 0, height = 0 }
	end
	for _, symbol in brackets do
		for _, tex in { "\\frac{a}{b}", "x", "" } do
			local body = MathParser.parse(tex).ast
			local node: MathParser.AstNode = { kind = "Delim", left = symbol, right = symbol, body = body }
			visit(MathLayout.layout(node, { measureText = zero }), function(part)
				if part.kind == "Path" then
					assertTrue(part.width > 0 and height(part) > 0, symbol .. " around " .. tex)
				end
			end)
		end
	end
end)

-- The font and the character that draw each operator, and the left, right, top and bottom of its ink in a label of size
-- 1. Then how tall LaTeX's is, in a formula of its own and elsewhere, as shares of the text size. All read from the
-- fonts. LaTeX also leaves a little room at both sides of an operator, which doesn't grow with it.
local OPERATOR_ROOM = 0.048
type OperatorFact = { face: string, text: string, ink: { number }, big: number, small: number }
local integral: OperatorFact = {
	face = "rbxasset://fonts/families/SourceSansPro.json Light Italic",
	text = "∫",
	ink = { -0.018, 0.295, 0.156, 0.909 },
	big = 1.923,
	small = 0.961,
}
local operatorFacts: { [string]: OperatorFact } = {
	["∑"] = {
		face = "rbxassetid://12187374273 Regular Normal", -- Italianno
		text = "∑",
		ink = { 0.008, 0.423, 0.156, 0.64 },
		big = 1.212,
		small = 0.865,
	},
	["∏"] = {
		face = "rbxassetid://12187374765 Medium Normal", -- Playfair Display
		text = "∏",
		ink = { 0.028, 0.545, 0.281, 0.947 },
		big = 1.212,
		small = 0.865,
	},
	["∫"] = integral,
	["∬"] = integral,
	["∭"] = integral,
	["∮"] = integral,
	["⋃"] = {
		face = "rbxassetid://12188570269 Light Normal", -- M PLUS Rounded 1c
		text = "⋃",
		ink = { 0.056, 0.484, 0.232, 0.879 },
		big = 1.212,
		small = 0.865,
	},
	["⋂"] = {
		face = "rbxassetid://12188570269 Light Normal",
		text = "⋂",
		ink = { 0.053, 0.48, 0.226, 0.872 },
		big = 1.212,
		small = 0.865,
	},
}
for symbol, fact in operatorFacts do
	runTest("operator: the ink of " .. symbol .. " has LaTeX's size and room, centred on the axis", function()
		for size = 4, 100 do
			for _, tex in { symbol, "\\textstyle" .. symbol } do
				local box = layout(tex, { fontSize = size })
				if tex ~= symbol then
					box = childrenOf(box)[1]
				end
				local name = tex .. " at size " .. size
				local drawnWith: { Box } = {}
				for _, label in ipairs(childrenOf(box)) do
					if label.payload.text == fact.text then
						table.insert(drawnWith, label)
					end
				end
				assertTrue(#drawnWith > 0, name .. " is drawn with " .. fact.text)
				assertEq(faceOf(drawnWith[1]), fact.face, name .. " face")
				local first, last = drawnWith[1], drawnWith[#drawnWith]
				local drawn, ink = first.payload.fontSize, fact.ink
				assertEq(box.payload.text, symbol, name .. " stands for")
				local room = OPERATOR_ROOM * size
				assertTrue(math.abs(first.x + ink[1] * drawn - room) <= 1.3, name .. " left")
				assertTrue(math.abs(last.x + ink[2] * drawn - (box.width - room)) <= 1.6, name .. " right")
				assertTrue(math.abs(first.y + ink[3] * drawn) <= 1, name .. " top")
				assertTrue(math.abs(first.y + ink[4] * drawn - height(box)) <= 1, name .. " bottom")
				local tall = size * (if tex == symbol then fact.big else fact.small)
				assertTrue(math.abs(height(box) - tall) <= 1, name .. " height")
				assertTrue(
					math.abs(box.ascent - height(box) / 2 - math.round(size / 4)) <= 0.5,
					name .. " centre"
				)
			end
		end
	end)
end

runTest("operator: larger in a formula of its own than inside a fraction or a script", function()
	local function drawnSize(box: Box): number
		local found = 0
		visit(box, function(part)
			if part.kind == "Text" and part.payload.text == "∑" then
				found = part.payload.fontSize
			end
		end)
		return found
	end
	assertEq(drawnSize(layout("\\sum", { fontSize = 40 })), 100, "on its own")
	assertEq(drawnSize(layout("\\textstyle\\sum", { fontSize = 40 })), 72, "in text style")
	assertEq(drawnSize(layout("\\frac{\\sum}{2}", { fontSize = 40 })), 61, "in a fraction: 34 pixels of text")
	assertEq(drawnSize(layout("\\frac{\\displaystyle\\sum}{2}", { fontSize = 40 })), 85, "unless asked")
	assertEq(drawnSize(layout("x^\\sum", { fontSize = 40 })), 50, "in a script: 28 pixels of text")
	assertEq(drawnSize(layout("\\sum", { fontSize = 90 })), 225, "as large as it has to be")
end)

runTest("operator: a double or triple integral is the single one, two or three times", function()
	local counts: { [string]: number } = { ["\\iint"] = 2, ["\\iiint"] = 3 }
	for tex, count in counts do
		local parts = childrenOf(layout(tex, { fontSize = 40 }))
		assertEq(#parts, count, tex .. " signs")
		for i = 2, count do
			assertEq(parts[i].payload.text, "∫", tex .. " sign " .. i)
			assertTrue(math.abs(parts[i].x - parts[i - 1].x - 0.45 * 40) <= 1.5, tex .. " step to sign " .. i)
			assertEq(parts[i].y, parts[1].y, tex .. " level of sign " .. i)
		end
	end
end)

runTest("operator: a script beside an integral is as close to it as in LaTeX", function()
	for _, size in { 20, 40, 80 } do
		local parts = childrenOf(layout("\\int^1", { fontSize = size }))
		local sign = childrenOf(parts[1])[1]
		local inkRight = parts[1].x + sign.x + integral.ink[2] * sign.payload.fontSize
		assertTrue(math.abs(parts[2].x - inkRight - 0.06 * size) <= 1, "at size " .. size)
	end
end)

runTest("operator: the ring of a contour integral is in the middle of the integral", function()
	local left, right, top, bottom = 0.036, 0.569, 0.239, 0.772 -- of the ink, read from the font
	for _, size in { 4, 8, 24, 60, 100 } do
		local box = layout("\\oint", { fontSize = size })
		local ring = childrenOf(box)[2]
		local drawn = ring.payload.fontSize
		assertEq(ring.payload.text, "○", "ring")
		assertEq(faceOf(ring), "rbxasset://fonts/families/Guru.json Regular Normal", "face")
		assertTrue(math.abs(ring.x + (left + right) / 2 * drawn - box.width / 2) <= 1, "centre across")
		assertTrue(math.abs(ring.y + (top + bottom) / 2 * drawn - height(box) / 2) <= 1, "centre down")
		assertTrue(math.abs((right - left) * drawn - 0.467 * size) <= 0.5, "diameter")
	end
end)

-- Whether the scripts of an operator are above and below it. Anything else has to be at its right.
local function areStacked(box: Box): boolean
	local parts = childrenOf(box)
	local base = parts[1]
	local stacked = 0
	for i = 2, #parts do
		local script = parts[i]
		if script.y + height(script) <= base.y or script.y >= base.y + height(base) then
			stacked += 1
		else
			assertTrue(script.x > base.x + base.width / 2, "beside the operator")
		end
	end
	assertTrue(stacked == 0 or stacked == #parts - 1, "both scripts in the same way")
	return stacked > 0
end

local function firstOperator(tex: string): Box
	local found: Box? = nil
	local function search(box: Box)
		local children: { Box } = box.children or {}
		local first = children[1]
		local isOperator = first ~= nil
			and #children > 1
			and (first.payload.style == "op" or first.kind == "Group")
		if isOperator and found == nil and #children <= 3 and children[2].kind ~= "Rule" then
			local label = if first.kind == "Group" then childrenOf(first)[1] else first
			if label ~= nil and label.payload.style == "op" then
				found = box
			end
		end
		for _, child in ipairs(children) do
			search(child)
		end
	end
	search(layout(tex, { fontSize = 40 }))
	return found or error("no operator with scripts in " .. tex, 2)
end

local stacking: { [string]: boolean } = {
	["\\sum_{i=1}^{n}"] = true,
	["\\prod_{i=1}^{n}"] = true,
	["\\bigcup_{i=1}"] = true,
	["\\bigcap^{n}"] = true,
	["\\lim_{x \\to 0}"] = true,
	["\\max_{x}"] = true,
	["\\operatorname*{best}_{x}"] = true,
	["\\int_0^1"] = false,
	["\\oint_C"] = false,
	["\\sin_x"] = false,
	["\\operatorname{best}_{x}"] = false,
	["\\frac{\\sum_{i=1}^{n}}{2}"] = false,
	["\\frac{\\lim_{x \\to 0}}{2}"] = false,
	["y^{\\sum_{i=1}^{n}}"] = false,
	["\\textstyle\\sum_{i=1}^{n}"] = false,
	["\\sum\\nolimits_{i=1}^{n}"] = false,
	["\\frac{\\displaystyle\\sum_{i=1}^{n}}{2}"] = true,
	["\\frac{\\sum\\limits_{i=1}^{n}}{2}"] = true,
	["\\int\\limits_0^1"] = true,
	["\\sqrt{\\sum_{i=1}^{n}}"] = true,
	["\\left(\\sum_{i=1}^{n}\\right)"] = true,
}
for tex, stacked in stacking do
	local where = if stacked then "above and below" else "beside"
	runTest("limits: " .. where .. " in " .. tex, function()
		assertEq(areStacked(firstOperator(tex)), stacked, "stacked")
	end)
end

runTest("limits: stacked ones are centred, and a wide one makes room for itself", function()
	for _, tex in { "\\sum_{i=1}^{n}", "\\sum_{i=1}^{n+m+k+1}", "\\lim_{x \\to 0}", "\\max_x" } do
		for _, size in { 10, 24, 50 } do
			local box = layout(tex, { fontSize = size })
			local parts = childrenOf(box)
			local widest = 0
			for _, part in ipairs(parts) do
				assertTrue(part.x >= 0 and part.x + part.width <= box.width, "inside the group")
				assertTrue(math.abs(part.x + part.width / 2 - box.width / 2) <= 1, "centred")
				widest = math.max(widest, part.width)
			end
			assertTrue(box.width - widest <= 1, "no wider than it has to be")
			assertEq(parts[1].y + parts[1].ascent, box.ascent, "the operator keeps its baseline")
		end
	end
end)

runTest("limits: those of a leaning integral follow its ends", function()
	local parts = childrenOf(layout("\\int\\limits_0^1", { fontSize = 40 }))
	local base, upper, lower = parts[1], parts[2], parts[3]
	local middle = base.x + base.width / 2
	assertTrue(upper.x + upper.width / 2 > middle, "upper to the right")
	assertTrue(lower.x + lower.width / 2 < middle, "lower to the left")

	local beside = childrenOf(layout("\\int_0^1", { fontSize = 40 }))
	assertTrue(beside[3].x < beside[2].x, "beside it, the lower one is further left")
end)

runTest("limits: tall ones beside an operator do not run into each other", function()
	for _, size in { 12, 24, 48 } do
		local parts =
			childrenOf(layout("\\int_{\\frac{a}{b}}^{\\frac{\\frac{c}{d}}{e}}", { fontSize = size }))
		assertTrue(parts[2].y + height(parts[2]) < parts[3].y, "a gap at size " .. size)
	end
end)

runTest("operator: a tree made by hand can use any symbol", function()
	local node: MathParser.AstNode = { kind = "BigOp", symbol = "⨁", lower = glyph("i") }
	local parts = childrenOf(MathLayout.layout(node, { measureText = fakeMeasure }))
	assertEq(parts[1].payload.text, "⨁", "drawn as text")
	assertEq(#parts, 2, "with its limit")
end)

runTest("style: a style command draws nothing and ends with its group", function()
	assertEq(layout("\\displaystyle").width, 0, "on its own")
	assertEq(layout("\\displaystyle x+y").width, layout("x+y").width, "before something")
	for _, group in { "{\\textstyle x}", "{\\textstyle}" } do
		assertEq(areStacked(childrenOf(layout(group .. "\\sum_i"))[2]), true, "not after " .. group)
	end
	assertEq(height(layout("{\\textstyle}")), height(layout("{}")), "one line high, like an empty group")
end)

-- The grid of a matrix, without its brackets, and how many columns it has.
local function gridOf(tex: string, size: number?): Box
	for _, part in ipairs(childrenOf(layout(tex, { fontSize = size or 24 }))) do
		if part.kind == "Group" and part.payload.text == nil and #childrenOf(part) > 1 then
			return part
		end
	end
	error("no grid in " .. tex, 2)
end

runTest("matrix: columns are centred, rows share a baseline, and nothing overlaps", function()
	for _, size in { 10, 24, 60 } do
		local tex =
			"\\begin{pmatrix} 1 & -0.5 & x \\\\ \\frac{a}{b} & 2 & y^2 \\\\ 100 & 3 & z \\end{pmatrix}"
		local grid = gridOf(tex, size)
		local cells = childrenOf(grid)
		assertEq(#cells, 9, "cells")
		local columnGap, rowGap = size, math.round(size / 4)
		for column = 1, 3 do
			local left, right = math.huge, 0
			for row = 0, 2 do
				local cell = cells[row * 3 + column]
				left = math.min(left, cell.x)
				right = math.max(right, cell.x + cell.width)
			end
			for row = 0, 2 do
				local cell = cells[row * 3 + column]
				assertTrue(
					math.abs(cell.x + cell.width / 2 - (left + right) / 2) <= 1,
					"centre of column " .. column
				)
				if column < 3 then
					assertTrue(cells[row * 3 + column + 1].x >= right + columnGap - 1, "room between columns")
				end
			end
		end
		local bottom = -rowGap
		for row = 0, 2 do
			local baseline = cells[row * 3 + 1].y + cells[row * 3 + 1].ascent
			local top, lowest = math.huge, 0
			for column = 1, 3 do
				local cell = cells[row * 3 + column]
				assertEq(cell.y + cell.ascent, baseline, "baseline of row " .. row)
				top, lowest = math.min(top, cell.y), math.max(lowest, cell.y + height(cell))
			end
			assertEq(top, bottom + rowGap, "room above row " .. row)
			bottom = lowest
		end
		assertEq(bottom, height(grid), "height")
	end
end)

runTest("matrix: every row is at least a line tall, also an empty one", function()
	local three = gridOf("\\begin{matrix} a \\\\ {} \\\\ b \\end{matrix}", 40)
	assertEq(height(three), 3 * 40 + 2 * 10, "three lines and two gaps")
	local function flat(text: string, _font: MathLayout.FontSpec, size: number): MathLayout.TextMetrics
		return { width = #text * size, height = 10 }
	end
	local low = layout("\\begin{matrix} a \\\\ b \\end{matrix}", { fontSize = 40, measureText = flat })
	assertEq(height(low), 2 * 40 + 10, "letters that are measured as low")
end)

runTest("matrix: centred on the axis, between brackets that nearly reach its ends", function()
	for _, size in { 12, 24, 50 } do
		local box = layout("\\begin{bmatrix} a & b \\\\ c & d \\end{bmatrix}", { fontSize = size })
		local parts = childrenOf(box)
		assertEq(#parts, 3, "bracket, grid, bracket")
		assertEq(height(parts[1]), height(parts[3]), "both brackets")
		for i, part in ipairs(parts) do
			local middle = box.ascent - part.y - height(part) / 2
			assertTrue(math.abs(middle - math.round(size / 4)) <= 0.5, "centre of part " .. i)
		end
		assertTrue(
			math.abs(height(parts[2]) - height(parts[1]) - 0.2 * size) <= 1.5,
			"a fifth of an em shorter"
		)
	end
end)

runTest("matrix: cases has one brace and columns that start at the same place", function()
	local tex = "\\begin{cases} 2x & \\text{if VIP} \\\\ x & \\text{otherwise} \\end{cases}"
	local parts = childrenOf(layout(tex))
	assertEq(#parts, 2, "a brace and the grid")
	assertEq(childrenOf(parts[1])[1].payload.text, "{", "brace")
	local cells = childrenOf(parts[2])
	assertEq(cells[1].x, 0, "first column")
	assertEq(cells[3].x, 0, "first column, second row")
	assertEq(cells[2].x, cells[4].x, "second column")
end)

runTest("matrix: short rows, one cell and none at all", function()
	local cells = childrenOf(gridOf("\\begin{matrix} a & b \\\\ c \\end{matrix}"))
	assertEq(#cells, 3, "a cell that isn't there takes no room")
	assertEq(cells[3].x, 0, "under the first")
	assertEq(layout("\\begin{pmatrix}x\\end{pmatrix}").width, layout("\\left(x\\right)").width, "one cell")
	assertTrue(layout("\\begin{pmatrix}\\end{pmatrix}").width > 0, "only brackets")
	assertEq(layout("\\begin{matrix}\\end{matrix}").width, 0, "nothing")
end)

runTest("matrix: cells are in text style", function()
	local cells = childrenOf(gridOf("\\begin{matrix} \\sum_i & a \\end{matrix}", 40))
	assertEq(areStacked(cells[1]), false, "limits beside")
end)

runTest("binom: two parts in brackets, as large as those of a fraction and without a line", function()
	local binom = childrenOf(childrenOf(layout("\\binom{n}{k}", { fontSize = 40 }))[1])
	assertEq(#binom, 3, "bracket, parts, bracket")
	local parts = childrenOf(binom[2])
	assertEq(#parts, 2, "no line")
	assertEq(binom[2].width, math.max(parts[1].width, parts[2].width), "no margins for a line either")
	assertEq(
		parts[1].payload.fontSize,
		childrenOf(layout("\\frac{n}{k}", { fontSize = 40 }))[1].payload.fontSize,
		"size"
	)
	assertTrue(parts[1].y + height(parts[1]) < parts[2].y, "one above the other")
	visit(binom[2], function(part)
		assertTrue(part.kind ~= "Rule", "no rule")
	end)
end)

-- One formula for each rule, for what has to hold in all of them.
local everything = {
	"x = \\frac{-b \\pm \\sqrt{b^2 - 4ac}}{2a}",
	"\\left\\lfloor 80 \\times \\frac{100}{100 + 40} \\right\\rfloor = 57",
	"\\sum_{k=0}^{24} 50 \\times 1.15^{k} \\approx 10{,}640",
	"1 - \\left(1 - \\frac{1}{200}\\right)^{300} \\approx 78\\%",
	"\\int_0^1 x^2 \\, dx = \\oint\\limits_C \\sqrt[3]{2}",
	"\\begin{pmatrix} 0.87 & -0.50 \\\\ 0.50 & 0.87 \\end{pmatrix}",
	"\\text{coins} = \\begin{cases} 2x & \\text{if VIP} \\\\ x & \\text{otherwise} \\end{cases}",
	"\\binom{n}{k} \\Bigl| \\lim_{x \\to 0} \\{ \\cdots \\ddots \\subseteq \\foo{a}",
	"x^{\\left\\langle \\frac{a}{b} \\middle/ \\bigcup_i c \\right\\}}_{\\begin{vmatrix} 1 \\\\ 2 \\end{vmatrix}}",
}
runTest("every rule: whole pixels, sizes that are not negative, and lines that can be drawn", function()
	local function zero()
		return { width = 0, height = 0 }
	end
	for _, tex in everything do
		for _, size in { 1, 2, 7, 14, 24, 47, 100 } do
			for _, measure in { fakeMeasure, zero } do
				visit(layout(tex, { fontSize = size, measureText = measure }), function(box)
					for _, field in { "x", "y", "width", "ascent", "descent" } do
						local value = (box :: any)[field]
						assertEq(value, math.round(value), `{field} of a {box.kind} in {tex} at {size}`)
					end
					assertTrue(box.width >= 0 and height(box) >= 0, `size of a {box.kind} in {tex} at {size}`)
					if box.kind == "Path" or box.kind == "Rule" then
						assertTrue(box.width > 0 and height(box) > 0, `{box.kind} in {tex} at {size}`)
					end
				end)
			end
		end
	end
end)

local function checkGroup(box: Box)
	if box.kind ~= "Group" then
		return
	end
	local children = childrenOf(box)
	if box.payload.text ~= nil and children[1].kind == "Text" then
		return -- the label of a sign is larger than the sign and sticks out
	end
	for i, child in ipairs(children) do
		assertTrue(child.x >= 0 and child.x + child.width <= box.width, "horizontal bounds of child " .. i)
		assertTrue(child.y >= 0 and child.y + height(child) <= height(box), "vertical bounds of child " .. i)
		for j = 1, i - 1 do
			local other = children[j]
			assertTrue(
				child.x >= other.x + other.width
					or other.x >= child.x + child.width
					or child.y >= other.y + height(other)
					or other.y >= child.y + height(child),
				"overlap between children " .. j .. " and " .. i
			)
		end
		checkGroup(child)
	end
end

for _, tex in
	{
		"x = \\frac{-b + 4ac}{2a}",
		"e^{-x^2} + \\sin^2 y",
		"f(x, y) = \\foo{z} + 1",
		"1 - \\left(1 - \\frac{1}{200}\\right)^{300}",
		"\\left\\lfloor 80 \\middle\\| \\frac{1}{2} \\right\\rceil \\Bigl\\{ x \\Bigr>",
		"\\lim_{x \\to 0} \\frac{\\sin x}{x} = \\max_{k \\in S}^2 x_k",
		"\\begin{bmatrix} 1 & \\frac{a}{b} \\\\ x^2 \\end{bmatrix} = \\binom{n}{k}",
	}
do
	runTest("groups: children fit without overlap in " .. tex, function()
		local row = layout(tex)
		assertEq(row.kind, "Group", "formula")
		checkGroup(row)
	end)
end

print(string.format("MathLayout.spec: %d passed, %d failed", passed, failed))
for _, msg in ipairs(failures) do
	warn(msg)
end

return {
	passed = passed,
	failed = failed,
	failures = failures,
}
