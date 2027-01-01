--!strict
-- tests/MathLayout.spec.luau
-- Layout rules, checked with a fake measureText so results don't depend on fonts or on Studio.

local MathLayout = require("../src/MathLayout")
local MathParser = require("../src/MathParser")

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
	-- In the default font the middle of + and = is a quarter of the text size above the baseline.
	local box = layout("\\frac{a}{b}", { fontSize = 40 })
	local rule = childrenOf(box)[2]
	assertEq(rule.kind, "Rule", "second child")
	assertEq(box.ascent - (rule.y + rule.ascent / 2), 10, "rule centre above the baseline")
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

-- A bracket on its own gives its own side, which tells a sign from an operator. \\left...\\right is TeX's "inner".
checkGaps("\\lfloor-x\\rfloor-y", { 0, 0, 0, 5, 5 })
checkGaps("\\lvert-x\\rvert-y", { 0, 0, 0, 5, 5 })
checkGaps("\\vert-x", { 5, 5 })
checkGaps("\\bigl(-x\\bigr)-y", { 0, 0, 0, 5, 5 })
checkGaps("a\\bigm|b", { 5, 5 })
checkGaps("a\\big|b", { 0, 0 })
checkGaps("2\\left(x\\right)+\\left(y\\right)^2z", { 3, 5, 5, 3 })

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

runTest("size: NaN counts as left out", function()
	local nan = 0 / 0
	local tex = "x^2+\\frac{a}{b_1}"
	local plain = layout(tex)
	local options: LayoutOptions = {
		fontSize = nan,
		minFontSize = nan,
		fracScale = nan,
		scriptScale = nan,
		ascentRatio = nan,
		mathAxisRatio = nan,
	}
	local function assertSame(box: Box, expected: Box)
		for _, field in { "x", "y", "width", "ascent", "descent" } do
			assertEq((box :: any)[field], (expected :: any)[field], field)
		end
		for i, child in ipairs(box.children or {}) do
			assertSame(child, childrenOf(expected)[i])
		end
	end
	assertSame(layout(tex, options), plain)
end)

local serif = "rbxasset://fonts/families/Merriweather.json"
local guru = "rbxasset://fonts/families/Guru.json"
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
		["+"] = { serif, "Light", "Normal" },
		["\\text{ab}"] = { serif, "Light", "Normal" },
		["12"] = { guru, "Regular", "Normal" },
		["1.5"] = { guru, "Regular", "Normal" },
		["\\alpha"] = { guru, "Regular", "Normal" },
		["\\equiv"] = { guru, "Regular", "Normal" },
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
		return layout(tex, { fonts = fonts }).payload.font
	end
	assertEq(fontOf("\\foo", { mono = own }), own, "mono")
	assertEq(fontOf("1", { digit = own, normal = normal }), own, "digit")
	assertEq(fontOf("1", { normal = normal }), normal, "numbers follow the normal font")
	assertEq(fontOf("\\alpha", { symbol = own }), own, "symbol")
	assertEq(fontOf("\\alpha", { normal = normal }).family, guru, "most fonts have no Greek")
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

runTest("text: a word stays one label when its numbers share its font", function()
	assertEq(drawnRuns(layout("\\text{Level 25}", { fonts = { normal = regular } })), "Level 25", "runs")
end)

runTest("fonts: every symbol command is drawn in a font that has its sign", function()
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
	local composed =
		{ "\\cdots", "\\vdots", "\\ddots", "\\subseteq", "\\supseteq", "\\ll", "\\gg", "\\prime" }
	for _, tex in composed do
		local box = layout(tex, { fontSize = 50 })
		assertEq(box.kind, "Group", tex .. " kind")
		assertEq(box.ascent, 39, tex .. " ascent")
		assertEq(box.descent, 11, tex .. " descent")
		for i, child in ipairs(childrenOf(box)) do
			assertTrue(child.x >= 0 and child.x + child.width <= box.width, tex .. " part " .. i)
		end
	end
	local unmeasured = childrenOf(layout("\\subseteq", {
		measureText = function()
			return { width = 0, height = 0 }
		end,
	}))
	assertTrue(unmeasured[2].width > 0, "the line of \\subseteq always has a width")
	local dots = childrenOf(layout("\\ddots", { fontSize = 50 }))
	assertTrue(dots[1].x < dots[2].x and dots[2].x < dots[3].x, "to the right")
	assertTrue(dots[1].y < dots[2].y and dots[2].y < dots[3].y, "and down")
end)

runTest("text: ascentRatio places the baseline of text, shown source and an empty row", function()
	for _, tex in { "x", "\\foo", "" } do
		local box = layout(tex, { fontSize = 20, ascentRatio = 0.6 })
		assertEq(box.ascent, 12, "ascent of '" .. tex .. "'")
		assertEq(box.descent, 8, "descent of '" .. tex .. "'")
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
	assertEq(frac.ascent - (rule.y + rule.ascent / 2), 16, "rule centre above the baseline")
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

runTest("script: an italic base shifts only the superscript and an upright base shifts neither", function()
	local italic = childrenOf(layout("x^2_3"))
	local upright = childrenOf(layout("1^2_3"))
	assertEq(italic[2].x - italic[1].width, 2, "italic sup")
	assertEq(italic[3].x - italic[1].width, 1, "italic sub")
	assertEq(upright[2].x - upright[1].width, 1, "upright sup")
	assertEq(upright[3].x - upright[1].width, 1, "upright sub")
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

local placeholders: { [string]: string } = {
	["\\sum_{i=1}^{n}"] = "[BigOp]",
	["\\begin{pmatrix}1&2\\end{pmatrix}"] = "[Matrix]",
}
for tex, placeholder in placeholders do
	runTest("fallback: " .. placeholder .. " is drawn, a custom renderer gets the source", function()
		local asked: string? = nil
		local box = layout(tex, {
			measureFallback = function(rawTex: string)
				asked = rawTex
				return nil
			end,
		})
		assertEq(box.kind, "Fallback", "kind")
		assertEq(box.payload.text, placeholder, "text to draw")
		assertEq(box.width, layout("\\text{" .. placeholder .. "}").width, "width of that text")
		assertEq(box.payload.rawTex, tex, "rawTex")
		assertEq(asked, tex, "source to measure")
	end)
end

runTest("fallback: a tree made by hand needs no source", function()
	local sum: MathParser.AstNode = { kind = "BigOp", symbol = "∑" }
	local box = MathLayout.layout(sum, { measureText = fakeMeasure })
	assertEq(box.payload.text, "[BigOp]", "text to draw")
	assertEq(box.payload.rawTex, "[BigOp]", "rawTex")
end)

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
			assertEq(bar.ascent, sign.payload.thickness, "one thickness")
			local fraction = childrenOf(layout("\\frac{a}{b}", { fontSize = size }))
			assertEq(bar.ascent, fraction[2].ascent, "as thick as a fraction's rule")
		end)
	end
end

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
		for i, point in ipairs(sign.payload.points) do
			assertTrue(point.x >= 0 and point.x <= sign.width, "x of point " .. i)
			assertTrue(point.y >= 0 and point.y <= height(sign), "y of point " .. i)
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
		local points: { any } = part.payload.points or {}
		for i, point in ipairs(points) do
			assertTrue(point.x >= 0 and point.x <= part.width, "x of point " .. i)
			assertTrue(point.y >= 0 and point.y <= height(part), "y of point " .. i)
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

runTest("bracket: any other character after \\left is drawn as text", function()
	local parts = childrenOf(layout("\\left+ \\frac{a}{b} \\right)"))
	assertEq(parts[1].kind, "Text", "kind")
	assertEq(parts[1].payload.text, "+", "text")
end)

runTest("bracket: the drawn character can be read from the boxes, in reading order", function()
	local function drawnText(box: Box): string
		local text = box.payload.text or ""
		for _, child in ipairs(box.children or {}) do
			text ..= drawnText(child)
		end
		return text
	end
	local tex = "\\left\\lfloor \\frac{a}{b} \\middle\\| \\frac{c}{d} \\right\\} \\sqrt{e} \\bigl( f \\bigr]"
	assertEq(drawnText(layout(tex)), "⌊ab‖cd}√e(f]", "text")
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

local function checkGroup(box: Box)
	if box.kind ~= "Group" then
		return
	end
	local children = childrenOf(box)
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
