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

print(string.format("MathLayout.spec: %d passed, %d failed", passed, failed))
for _, msg in ipairs(failures) do
	warn(msg)
end

return {
	passed = passed,
	failed = failed,
	failures = failures,
}
