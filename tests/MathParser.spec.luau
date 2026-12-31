--!strict
-- tests/MathParser.spec.luau
-- Standalone unit suite for MathParser.luau (uses Luau require-by-string).

local MathParser = require("../src/MathParser")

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

runTest("valid: empty and whitespace-only input", function()
	local res = MathParser.parse("   \t\n  ")
	assertEq(#res.errors, 0, "error count")
	assertEq(res.ast.kind, "Row", "root kind")
	assertEq(#(res.ast :: MathParser.RowNode).children, 0, "empty children")
end)

runTest("valid: math-mode variables, numbers, and minus sign", function()
	local res = MathParser.parse("2xy - 3.5")
	assertEq(#res.errors, 0, "error count")
	local children = (res.ast :: MathParser.RowNode).children
	assertEq(#children, 5, "child count")
	assertEq((children[1] :: MathParser.GlyphNode).text, "2", "number")
	assertEq((children[2] :: MathParser.GlyphNode).text, "x", "var x")
	assertEq((children[2] :: MathParser.GlyphNode).style, "italic", "x style")
	assertEq((children[3] :: MathParser.GlyphNode).text, "y", "var y")
	assertEq((children[4] :: MathParser.GlyphNode).text, "−", "unicode minus")
	assertEq((children[5] :: MathParser.GlyphNode).text, "3.5", "decimal")
end)

runTest("valid: quadratic formula with frac, sqrt, scripts, and pm", function()
	local res = MathParser.parse("x = \\frac{-b \\pm \\sqrt{b^2 - 4ac}}{2a}")
	assertEq(#res.errors, 0, "error count")
	local children = (res.ast :: MathParser.RowNode).children
	assertEq(#children, 3, "x, =, frac")
	assertEq(children[3].kind, "Frac", "frac node")
end)

runTest("valid: unbraced single-token arguments for frac and sqrt", function()
	local res = MathParser.parse("\\frac 1 2 + \\sqrt x")
	assertEq(#res.errors, 0, "error count")
	local children = (res.ast :: MathParser.RowNode).children
	local frac = children[1] :: MathParser.FracNode
	assertEq((frac.num :: MathParser.GlyphNode).text, "1", "num")
	assertEq((frac.den :: MathParser.GlyphNode).text, "2", "den")
	assertEq(((children[3] :: MathParser.SqrtNode).body :: MathParser.GlyphNode).text, "x", "sqrt body")
end)

runTest("valid: sqrt with optional root index", function()
	local res = MathParser.parse("\\sqrt[3]{x + 1}")
	assertEq(#res.errors, 0, "error count")
	local node = res.ast :: MathParser.SqrtNode
	assertTrue(node.index ~= nil, "index present")
	assertEq((node.index :: MathParser.GlyphNode).text, "3", "index value")
end)

runTest("valid: order-independent sub/sup on variables and BigOp", function()
	local a = MathParser.parse("x_i^2")
	local b = MathParser.parse("x^2_i")
	assertEq(#a.errors, 0, "a errors")
	assertEq(#b.errors, 0, "b errors")
	assertEq(((a.ast :: MathParser.ScriptNode).sup :: MathParser.GlyphNode).text, "2", "a sup")
	assertEq(((a.ast :: MathParser.ScriptNode).sub :: MathParser.GlyphNode).text, "i", "a sub")
	assertEq(((b.ast :: MathParser.ScriptNode).sup :: MathParser.GlyphNode).text, "2", "b sup")
	assertEq(((b.ast :: MathParser.ScriptNode).sub :: MathParser.GlyphNode).text, "i", "b sub")

	local sumRes = MathParser.parse("\\sum_{i=1}^{n} i^2")
	assertEq(#sumRes.errors, 0, "sum errors")
	local bigOp = (sumRes.ast :: MathParser.RowNode).children[1] :: MathParser.BigOpNode
	assertEq(bigOp.symbol, "∑", "sum glyph")
	assertTrue(bigOp.lower ~= nil and bigOp.upper ~= nil, "limits attached")
end)

runTest("valid: stretchy delimiters including invisible right dot", function()
	local res = MathParser.parse("\\left( \\frac{a}{b} \\right.")
	assertEq(#res.errors, 0, "error count")
	local d = res.ast :: MathParser.DelimNode
	assertEq(d.left, "(", "left delim")
	assertEq(d.right, "", "invisible right delim")
	assertEq(d.body.kind, "Frac", "inner frac")
end)

runTest("valid: pmatrix environment with trailing row separator", function()
	local res = MathParser.parse("\\begin{pmatrix} 1 & 2 \\\\ 3 & 4 \\\\ \\end{pmatrix}")
	assertEq(#res.errors, 0, "error count")
	local mat = res.ast :: MathParser.MatrixNode
	assertEq(mat.delim, "()", "pmatrix delims")
	assertEq(#mat.rows, 2, "row count")
	assertEq(#mat.rows[1], 2, "row 1 cols")
	assertEq(#mat.rows[2], 2, "row 2 cols")
end)

runTest("valid: upright function names, Greek, and UTF-8 passthrough", function()
	local res = MathParser.parse("\\sin(\\theta) + π")
	assertEq(#res.errors, 0, "error count")
	local children = (res.ast :: MathParser.RowNode).children
	assertEq((children[1] :: MathParser.GlyphNode).text, "sin", "sin text")
	assertEq((children[1] :: MathParser.GlyphNode).style, "op", "sin op style")
	assertEq((children[3] :: MathParser.GlyphNode).text, "θ", "theta glyph")
	assertEq((children[6] :: MathParser.GlyphNode).text, "π", "utf8 pi")
end)

runTest("valid: \\text keeps the spaces between words", function()
	local res = MathParser.parse("\\text{speed of light}")
	assertEq(#res.errors, 0, "error count")
	assertEq((res.ast :: MathParser.GlyphNode).text, "speed of light", "words")

	local inline = MathParser.parse("x \\text{ if } y")
	assertEq(#inline.errors, 0, "inline error count")
	local children = (inline.ast :: MathParser.RowNode).children
	assertEq((children[2] :: MathParser.GlyphNode).text, " if ", "spaces next to the braces")
end)

runTest("valid: \\text, \\mathrm and \\operatorname decode commands and drop grouping braces", function()
	local expected: { [string]: string } = {
		["\\text{50\\% off}"] = "50% off",
		["\\text{a {b} c}"] = "a b c",
		["\\mathrm{k g}"] = "kg",
		["\\mathrm{\\mu m}"] = "μm",
		["\\operatorname{arg\\,max}"] = "arg max",
	}
	for tex, text in expected do
		local res = MathParser.parse(tex)
		assertEq(#res.errors, 0, tex .. " error count")
		assertEq((res.ast :: MathParser.GlyphNode).text, text, tex)
	end
end)

runTest("valid: unbraced arguments take one digit, as in LaTeX", function()
	local half = MathParser.parse("\\frac12")
	assertEq(#half.errors, 0, "error count")
	local frac = half.ast :: MathParser.FracNode
	assertEq((frac.num :: MathParser.GlyphNode).text, "1", "num")
	assertEq((frac.den :: MathParser.GlyphNode).text, "2", "den")

	local children = (MathParser.parse("x^10").ast :: MathParser.RowNode).children
	assertEq(#children, 2, "script, then the second digit")
	assertEq(((children[1] :: MathParser.ScriptNode).sup :: MathParser.GlyphNode).text, "1", "superscript")
	assertEq((children[2] :: MathParser.GlyphNode).text, "0", "second digit")

	local braced = MathParser.parse("x^{10}").ast :: MathParser.ScriptNode
	assertEq((braced.sup :: MathParser.GlyphNode).text, "10", "braces keep both digits")
end)

runTest("valid: \\quad is one em, \\qquad is two, and ~ is a space", function()
	-- A space in the default font is a quarter of an em wide.
	assertEq((MathParser.parse("\\quad").ast :: MathParser.GlyphNode).text, "    ", "quad")
	assertEq((MathParser.parse("\\qquad").ast :: MathParser.GlyphNode).text, "        ", "qquad")

	local children = (MathParser.parse("a~b").ast :: MathParser.RowNode).children
	assertEq(#children, 3, "a, space, b")
	assertEq((children[2] :: MathParser.GlyphNode).text, " ", "tie in math")
	assertEq((MathParser.parse("\\text{a~b}").ast :: MathParser.GlyphNode).text, "a b", "tie in \\text")
end)

runTest("valid: \\sim uses a character that Roblox fonts have", function()
	-- U+223C draws as a missing-character box in Roblox.
	assertEq((MathParser.parse("\\sim").ast :: MathParser.GlyphNode).text, "~", "sim")
end)

runTest("valid: braces around a symbol are kept, because they turn off its spacing", function()
	local children = (MathParser.parse("1{,}000").ast :: MathParser.RowNode).children
	assertEq(#children, 3, "1, braced comma, 000")
	assertEq(children[2].kind, "Row", "braced comma")
	local inner = (children[2] :: MathParser.RowNode).children
	assertEq(#inner, 1, "one symbol in the braces")
	assertEq((inner[1] :: MathParser.GlyphNode).text, ",", "comma")

	local script = MathParser.parse("{x}^2").ast :: MathParser.ScriptNode
	assertEq(script.base.kind, "Glyph", "a braced letter is still an italic letter")
end)

runTest("malformed: trailing backslash", function()
	assertTrue(#MathParser.parse("x + \\").errors >= 1, "expected trailing backslash error")
end)

runTest("malformed: unclosed brace group", function()
	local res = MathParser.parse("\\frac{a + b}{c")
	assertTrue(#res.errors >= 1, "expected unclosed brace error")
	assertEq(res.ast.kind, "Frac", "still produces Frac node")
end)

runTest("malformed: stray closing brace at top level", function()
	assertTrue(#MathParser.parse("x + 1}").errors >= 1, "expected trailing token error")
end)

runTest("malformed: stray matrix separators outside environment", function()
	assertTrue(#MathParser.parse("a & b").errors >= 1, "expected error on stray &")
	assertTrue(#MathParser.parse("a \\\\ b").errors >= 1, "expected error on stray \\\\")
end)

runTest("malformed: missing arguments on frac", function()
	local resNone = MathParser.parse("\\frac")
	assertTrue(#resNone.errors >= 2, "expected 2 missing-arg errors")
	assertEq(resNone.ast.kind, "Frac", "produces Frac safely")

	local resOne = MathParser.parse("\\frac{a}")
	assertTrue(#resOne.errors >= 1, "expected missing denominator error")
end)

runTest("malformed: unclosed sqrt optional index and missing body", function()
	local res = MathParser.parse("\\sqrt[3")
	assertTrue(#res.errors >= 2, "expected missing ] and missing body errors")
	assertEq(res.ast.kind, "Sqrt", "produces Sqrt safely")
end)

runTest("malformed: missing matching \\right for \\left", function()
	local res = MathParser.parse("\\left( x + 1")
	assertTrue(#res.errors >= 1, "expected missing \\right error")
	assertEq((res.ast :: MathParser.DelimNode).right, "", "empty right delim")
end)

runTest("malformed: orphan \\right without \\left", function()
	assertTrue(#MathParser.parse("x + 1 \\right)").errors >= 1, "expected trailing \\right error")
end)

runTest("malformed: leading superscript and subscript without base", function()
	assertTrue(#MathParser.parse("^2").errors >= 1, "expected unexpected ^ error")
	assertTrue(#MathParser.parse("_i").errors >= 1, "expected unexpected _ error")
end)

runTest("malformed: duplicate superscripts and subscripts", function()
	local resSup = MathParser.parse("x^2^3")
	assertTrue(#resSup.errors >= 1, "expected duplicate superscript error")
	assertEq(resSup.ast.kind, "Script", "still returns Script")
	assertTrue(#MathParser.parse("a_1_2").errors >= 1, "expected duplicate subscript error")
end)

runTest("malformed: unclosed matrix environment", function()
	local res = MathParser.parse("\\begin{bmatrix} 1 & 2 \\\\ 3 & 4")
	assertTrue(#res.errors >= 1, "expected unclosed matrix error")
	assertEq(#(res.ast :: MathParser.MatrixNode).rows, 2, "parsed both rows")
end)

runTest("malformed: mismatched \\begin and \\end environment names", function()
	local res = MathParser.parse("\\begin{pmatrix} 1 & 2 \\end{bmatrix}")
	assertTrue(#res.errors >= 1, "expected mismatched environment error")
	assertEq(res.ast.kind, "Matrix", "still produces Matrix node")
end)

runTest("malformed: \\begin without environment group", function()
	local res = MathParser.parse("\\begin x")
	assertTrue(#res.errors >= 1, "expected missing environment name error")
	assertEq((res.ast :: MathParser.RowNode).children[1].kind, "Fallback", "emits Fallback")
end)

runTest("malformed: unclosed \\text and \\begin name groups", function()
	assertTrue(#MathParser.parse("\\text{abc").errors >= 1, "expected unclosed \\text error")
	assertTrue(#MathParser.parse("\\begin{pmatrix").errors >= 1, "expected unclosed \\begin name error")
end)

runTest("malformed: unclosed unsupported environment", function()
	local res = MathParser.parse("\\begin{cases} 1 & 2")
	assertTrue(#res.errors >= 1, "expected missing \\end error")
	assertEq((res.ast :: MathParser.FallbackNode).rawTex, "\\begin{cases} 1 & 2", "keeps what was written")
end)

runTest("fallback: unsupported command emits Fallback node for Option B", function()
	local res = MathParser.parse("\\unknowncmd + x")
	assertEq(#res.errors, 0, "unsupported command uses Fallback without hard error")
	local children = (res.ast :: MathParser.RowNode).children
	assertEq(children[1].kind, "Fallback", "Fallback kind")
	assertEq((children[1] :: MathParser.FallbackNode).rawTex, "\\unknowncmd", "rawTex preserved")
end)

runTest("fallback: unsupported environment emits Fallback preserving rawTex", function()
	local res = MathParser.parse("\\begin{tikzpicture}\\draw(0,0)--(1,1);\\end{tikzpicture}")
	assertEq(#res.errors, 0, "clean Fallback handoff")
	local fb = res.ast :: MathParser.FallbackNode
	assertEq(fb.kind, "Fallback", "Fallback kind")
	assertTrue(string.find(fb.rawTex, "\\begin{tikzpicture}", 1, true) ~= nil, "begin preserved")
	assertTrue(string.find(fb.rawTex, "\\end{tikzpicture}", 1, true) ~= nil, "end preserved")
end)

runTest("fallback: unsupported command and nested environment inside matrix cells", function()
	local tex =
		"\\begin{pmatrix} x^2 & \\customop + 1 \\\\ \\frac{1}{2} & \\begin{cases} 1 & x > 0 \\\\ 0 & x \\le 0 \\end{cases} \\end{pmatrix}"
	local res = MathParser.parse(tex)
	assertEq(#res.errors, 0, "error count")
	local mat = res.ast :: MathParser.MatrixNode
	assertEq(mat.kind, "Matrix", "outer Matrix")
	assertEq(#mat.rows, 2, "row count")
	assertEq(#mat.rows[1], 2, "row 1 cols")
	assertEq(#mat.rows[2], 2, "row 2 cols")
	assertEq(mat.rows[1][1].kind, "Script", "cell (1,1) Script")
	local cell12 = (mat.rows[1][2] :: MathParser.RowNode).children
	assertEq(cell12[1].kind, "Fallback", "cell (1,2) Fallback command")
	assertEq((cell12[1] :: MathParser.FallbackNode).rawTex, "\\customop", "cell (1,2) rawTex")
	assertEq(mat.rows[2][1].kind, "Frac", "cell (2,1) Frac")
	local cell22 = mat.rows[2][2] :: MathParser.FallbackNode
	assertEq(cell22.kind, "Fallback", "cell (2,2) Fallback env")
	assertTrue(string.find(cell22.rawTex, "\\begin{cases}", 1, true) ~= nil, "cases begin preserved")
	assertTrue(string.find(cell22.rawTex, "\\end{cases}", 1, true) ~= nil, "cases end preserved")
	assertTrue(string.find(cell22.rawTex, "\\\\", 1, true) ~= nil, "inner rowsep preserved")
	assertTrue(string.find(cell22.rawTex, "&", 1, true) ~= nil, "inner colsep preserved")
end)

runTest("fallback: rawTex is an exact copy of the source", function()
	local env = "\\begin{cases} 1 & x \\le y \\\\ 0 & \\text{else} \\end{cases}"
	local res = MathParser.parse("f = " .. env .. " + 1")
	assertEq(#res.errors, 0, "error count")
	local children = (res.ast :: MathParser.RowNode).children
	assertEq(#children, 5, "f, =, environment, +, 1")
	assertEq((children[3] :: MathParser.FallbackNode).rawTex, env, "rawTex")
end)

runTest("fallback: nested environments with the same name stay whole", function()
	local env = "\\begin{cases} \\begin{cases} a \\end{cases} & b \\end{cases}"
	local res = MathParser.parse(env)
	assertEq(#res.errors, 0, "error count")
	assertEq((res.ast :: MathParser.FallbackNode).rawTex, env, "rawTex")
end)

runTest("fallback: unsupported commands keep their brace arguments", function()
	local res = MathParser.parse("\\overline{A B} + \\binom{n}{k}")
	assertEq(#res.errors, 0, "error count")
	local children = (res.ast :: MathParser.RowNode).children
	assertEq(#children, 3, "overline, +, binom")
	assertEq((children[1] :: MathParser.FallbackNode).rawTex, "\\overline{A B}", "one argument")
	assertEq((children[3] :: MathParser.FallbackNode).rawTex, "\\binom{n}{k}", "two arguments")
end)

runTest("safety: max recursion depth prevents stack overflow", function()
	local deep = string.rep("{", 40) .. "x" .. string.rep("}", 40)
	assertTrue(#MathParser.parse(deep, { maxDepth = 8 }).errors >= 1, "expected max depth error")
end)

runTest("safety: max token limit truncates oversized input cleanly", function()
	local longExpr = string.rep("x+", 200) .. "x"
	assertTrue(#MathParser.parse(longExpr, { maxTokens = 50 }).errors >= 1, "expected token limit error")
end)

print(string.format("MathParser.spec: %d passed, %d failed", passed, failed))
for _, msg in ipairs(failures) do
	warn(msg)
end

return {
	passed = passed,
	failed = failed,
	failures = failures,
}
