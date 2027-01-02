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

-- The tree as text: /x/ is italic, [a b] a row, (a)/(b) a fraction and <a> a fallback.
local function show(node: MathParser.AstNode): string
	local function scripts(sup: MathParser.AstNode?, sub: MathParser.AstNode?): string
		return (if sup then "^" .. show(sup) else "") .. (if sub then "_" .. show(sub) else "")
	end
	if node.kind == "Glyph" then
		local limits = if node.limits then ":" .. node.limits else ""
		return if node.style == "italic" then "/" .. node.text .. "/" else node.text .. limits
	elseif node.kind == "Row" then
		local parts: { string } = {}
		for _, child in ipairs(node.children) do
			table.insert(parts, show(child))
		end
		return "[" .. table.concat(parts, " ") .. "]"
	elseif node.kind == "Frac" then
		return "("
			.. show(node.num)
			.. ")"
			.. (if node.bar == false then "|" else "/")
			.. "("
			.. show(node.den)
			.. ")"
	elseif node.kind == "Script" then
		return show(node.base) .. scripts(node.sup, node.sub)
	elseif node.kind == "BigOp" then
		local limits = if node.limits then ":" .. node.limits else ""
		return node.symbol .. limits .. scripts(node.upper, node.lower)
	elseif node.kind == "Style" then
		return node.style
	elseif node.kind == "Matrix" then
		local rows: { string } = {}
		for _, row in ipairs(node.rows) do
			local cells: { string } = {}
			for _, cell in ipairs(row) do
				table.insert(cells, show(cell))
			end
			table.insert(rows, table.concat(cells, " & "))
		end
		return (node.delim or "") .. (node.align or "") .. "⟪" .. table.concat(rows, " ; ") .. "⟫"
	elseif node.kind == "Delim" then
		local parts = { "⟦" .. node.left, show(node.body) }
		for _, part in ipairs(node.rest or {}) do
			table.insert(parts, "¦" .. part.symbol)
			table.insert(parts, show(part.body))
		end
		return table.concat(parts, " ") .. " " .. node.right .. "⟧"
	elseif node.kind == "Bracket" then
		return string.format("%s%s*%g", node.side, node.symbol, node.size)
	elseif node.kind == "Fallback" then
		return "<" .. node.rawTex .. ">"
	end
	return node.kind
end

local function checkTree(tex: string, tree: string, errorCount: number)
	local res = MathParser.parse(tex)
	assertEq(show(res.ast), tree, tex)
	assertEq(#res.errors, errorCount, tex .. " error count")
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

runTest("valid: \\mathrm makes letters upright and reads the rest as math", function()
	checkTree("\\mathrm{H_2O}", "[H_2 O]", 0)
	checkTree("\\mathrm{m/s^2}", "[m / s^2]", 0)
	checkTree("\\mathrm{a-b}", "[a − b]", 0)
	checkTree("\\mathrm{CO2\\pm\\mu g}", "[CO2 ± μg]", 0)
	checkTree("\\mathrm{x^\\mu}", "x^μ", 0)
	checkTree("\\mathrm{x^ab}", "[x^a b]", 0)
	checkTree("\\mathrm{\\frac{kg}{m^{ab}}}", "(kg)/(m^ab)", 0)
	checkTree("\\int f\\mathrm dx", "[∫ /f/ d /x/]", 0)
	checkTree("\\mathrm{\\mathrm{a}b}c", "[[a b] /c/]", 0)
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
	-- A space in the default font is a fifth of an em wide.
	assertEq((MathParser.parse("\\quad").ast :: MathParser.GlyphNode).text, string.rep(" ", 5), "quad")
	assertEq((MathParser.parse("\\qquad").ast :: MathParser.GlyphNode).text, string.rep(" ", 10), "qquad")

	local children = (MathParser.parse("a~b").ast :: MathParser.RowNode).children
	assertEq(#children, 3, "a, space, b")
	assertEq((children[2] :: MathParser.GlyphNode).text, " ", "tie in math")
	assertEq((MathParser.parse("\\text{a~b}").ast :: MathParser.GlyphNode).text, "a b", "tie in \\text")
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

-- Every command the README lists, with the character it draws.
local commandLists: { [string]: MathParser.GlyphStyle } = {
	["alpha α beta β gamma γ delta δ epsilon ϵ varepsilon ε zeta ζ eta η theta θ vartheta ϑ iota ι"] = "italic",
	["kappa κ lambda λ mu μ nu ν xi ξ pi π rho ρ sigma σ tau τ upsilon υ phi ϕ varphi φ chi χ"] = "italic",
	["psi ψ omega ω"] = "italic",
	["Gamma Γ Delta Δ Theta Θ Lambda Λ Xi Ξ Pi Π Sigma Σ Phi Φ Psi Ψ Omega Ω"] = "normal",
	["pm ± mp ∓ times × div ÷ cdot · circ ∘ cup ∪ cap ∩ vdots ⋮ ddots ⋱"] = "normal",
	["le ≤ leq ≤ ge ≥ geq ≥ ne ≠ neq ≠ approx ≈ equiv ≡ sim ∼ in ∈ notin ∉ subset ⊂ subseteq ⊆"] = "normal",
	["supset ⊃ supseteq ⊇ ni ∋ mid ∣ parallel ∥ perp ⊥ cong ≅ simeq ≃ propto ∝ ll ≪ gg ≫"] = "normal",
	["to → rightarrow → leftarrow ← Rightarrow ⇒ Leftarrow ⇐ Leftrightarrow ⇔"] = "normal",
	["leftrightarrow ↔ uparrow ↑ downarrow ↓ implies ⇒ iff ⇔ therefore ∴ because ∵"] = "normal",
	["land ∧ wedge ∧ lor ∨ vee ∨ neg ¬ lnot ¬ setminus ∖ ast ∗ bullet • angle ∠ triangle △"] = "normal",
	["varnothing ∅ prime ′ hbar ℏ ell ℓ"] = "normal",
	["infty ∞ partial ∂ nabla ∇ forall ∀ exists ∃ emptyset ∅ dots … ldots … cdots ⋯ degree °"] = "normal",
	["{ { } } % % _ _ & & # # $ $ | ‖"] = "normal",
	["lbrace { rbrace } lbrack [ rbrack ] vert | Vert ‖"] = "normal",
	["sin sin cos cos tan tan cot cot sec sec csc csc arcsin arcsin arccos arccos arctan arctan"] = "op",
	["sinh sinh cosh cosh tanh tanh log log ln ln exp exp lim lim det det max max min min"] = "op",
	["gcd gcd mod mod bmod mod sup sup inf inf arg arg deg deg dim dim hom hom ker ker Pr Pr"] = "op",
}
for list, style in commandLists do
	for name, character in string.gmatch(list, "(%S+) (%S+)") do
		runTest("commands: \\" .. name, function()
			local res = MathParser.parse("\\" .. name)
			assertEq(#res.errors, 0, "error count")
			local glyph = res.ast :: MathParser.GlyphNode
			assertEq(glyph.kind, "Glyph", "kind")
			assertEq(glyph.text, character, "character")
			assertEq(glyph.style, style, "style")
		end)
	end
end

runTest("commands: spaces, fractions, big operators, matrices and brackets", function()
	for _, name in { " ", ",", ":", ";" } do
		checkTree("a\\" .. name .. "b", "[/a/   /b/]", 0)
	end
	checkTree("a\\!b", "[/a/  /b/]", 0)
	for _, name in { "frac", "dfrac", "tfrac", "cfrac" } do
		checkTree("\\" .. name .. "{1}{2}", "(1)/(2)", 0)
	end
	for _, name in { "binom", "dbinom", "tbinom" } do
		checkTree("\\" .. name .. "{n}{k}", "[⟦( (/n/)|(/k/) )⟧]", 0)
	end
	checkTree("\\binom nk + \\binom12", "[[⟦( (/n/)|(/k/) )⟧] + [⟦( (1)|(2) )⟧]]", 0)
	local operators = "sum ∑ prod ∏ int ∫ iint ∬ iiint ∭ oint ∮ bigcup ⋃ bigcap ⋂"
	for name, symbol in string.gmatch(operators, "(%S+) (%S+)") do
		assertEq((MathParser.parse("\\" .. name).ast :: MathParser.BigOpNode).symbol, symbol, name)
	end
	local delims: { [string]: string } =
		{ pmatrix = "()", bmatrix = "[]", Bmatrix = "{}", vmatrix = "||", Vmatrix = "‖‖", cases = "{" }
	for name, delim in delims do
		local res = MathParser.parse("\\begin{" .. name .. "}1\\end{" .. name .. "}")
		assertEq((res.ast :: MathParser.MatrixNode).delim, delim, name)
	end
	assertEq(
		(MathParser.parse("\\begin{matrix}1\\end{matrix}").ast :: MathParser.MatrixNode).delim,
		nil,
		"matrix"
	)
	local brackets: { [string]: string } = {
		["( ("] = ") )",
		["[ ["] = "] ]",
		["\\{ {"] = "\\} }",
		["| |"] = "\\| ‖",
		["\\langle ⟨"] = "\\rangle ⟩",
		["\\lfloor ⌊"] = "\\rfloor ⌋",
		["\\lceil ⌈"] = "\\rceil ⌉",
		["\\lbrace {"] = "\\rbrace }",
		["\\lbrack ["] = "\\rbrack ]",
		["\\lvert |"] = "\\rvert |",
		["\\lVert ‖"] = "\\rVert ‖",
		["\\vert |"] = "\\Vert ‖",
		["< ⟨"] = "> ⟩",
		["⟨ ⟨"] = "⟩ ⟩",
		["⌊ ⌊"] = "⌋ ⌋",
		["⌈ ⌈"] = "⌉ ⌉",
		["‖ ‖"] = "‖ ‖",
		["/ /"] = ". ",
	}
	for left, right in brackets do
		local opening, closing = string.split(left, " "), string.split(right, " ")
		local res = MathParser.parse("\\left" .. opening[1] .. " x \\right" .. closing[1])
		assertEq(#res.errors, 0, left .. " error count")
		assertEq((res.ast :: MathParser.DelimNode).left, opening[2], left)
		assertEq((res.ast :: MathParser.DelimNode).right, closing[2], right)
	end
end)

runTest("commands: a bracket on its own knows its side, typed or as a command", function()
	checkTree("\\lfloor x \\rfloor", "[open⌊*1 /x/ close⌋*1]", 0)
	checkTree("\\lceil x \\rceil", "[open⌈*1 /x/ close⌉*1]", 0)
	checkTree("\\langle x \\rangle", "[open⟨*1 /x/ close⟩*1]", 0)
	checkTree("\\lvert x \\rvert", "[open|*1 /x/ close|*1]", 0)
	checkTree("\\lVert x \\rVert", "[open‖*1 /x/ close‖*1]", 0)
	checkTree(
		"⌊x⌋⌈y⌉⟨z⟩",
		"[open⌊*1 /x/ close⌋*1 open⌈*1 /y/ close⌉*1 open⟨*1 /z/ close⟩*1]",
		0
	)
	checkTree("|x|", "[| /x/ |]", 0)
	checkTree("\\lfloor x \\rfloor^2", "[open⌊*1 /x/ close⌋*1^2]", 0)
end)

runTest("commands: \\big and its larger sizes", function()
	for name, size in { big = "1.2", Big = "1.8", bigg = "2.4", Bigg = "3" } :: { [string]: string } do
		checkTree("\\" .. name .. "(", "ord(*" .. size, 0)
		checkTree("\\" .. name .. "l\\{", "open{*" .. size, 0)
		checkTree("\\" .. name .. "r\\rangle", "close⟩*" .. size, 0)
		checkTree("\\" .. name .. "m|", "rel|*" .. size, 0)
	end
	checkTree("\\bigl[x\\bigr]^2", "[open[*1.2 /x/ close]*1.2^2]", 0)
	checkTree("\\big.", "ord*1.2", 0)
end)

runTest("valid: \\middle splits what is between \\left and \\right", function()
	checkTree("\\left( a \\middle| b \\right)", "⟦( /a/ ¦| /b/ )⟧", 0)
	checkTree(
		"\\left\\{ a \\middle/ b + c \\middle\\| d \\right.",
		"⟦{ /a/ ¦/ [/b/ + /c/] ¦‖ /d/ ⟧",
		0
	)
	checkTree("\\left( \\middle| \\right)", "⟦( [] ¦| [] )⟧", 0)
	local plain = MathParser.parse("\\left( a \\right)").ast :: MathParser.DelimNode
	assertEq(plain.rest, nil, "without \\middle")
	local raw = "\\left( a \\middle| b \\right)"
	assertEq((MathParser.parse(raw).ast :: MathParser.DelimNode).rawTex, raw, "rawTex")
end)

runTest("malformed: a missing or unknown bracket", function()
	checkTree("{\\left} + y", "[[⟦ [] ⟧] + /y/]", 2)
	checkTree("{\\big} + y", "[[ord*1.2] + /y/]", 1)
	checkTree("\\left( a \\right", "⟦( /a/ ⟧", 1)
	for _, tex in { "{\\left} + y", "{\\big} + y", "\\left\\uparrow a \\right)" } do
		for _, message in MathParser.parse(tex).errors do
			assertTrue(string.find(message, "position %d+$") ~= nil, message)
		end
	end
end)

runTest("malformed: a bracket of LaTeX's that isn't supported is left out", function()
	local names = "uparrow downarrow updownarrow Uparrow Downarrow Updownarrow arrowvert Arrowvert bracevert backslash "
		.. "lgroup rgroup lmoustache rmoustache llbracket rrbracket ulcorner urcorner llcorner lrcorner"
	for name in string.gmatch(names, "%a+") do
		checkTree(`\\left\\{name} x \\right)`, "⟦ /x/ )⟧", 1)
		local message = MathParser.parse(`\\big\\{name}`).errors[1]
		assertEq(message, `Unsupported delimiter \\{name} at position 5`, "message")
	end
end)

runTest("malformed: what is no bracket after \\left or \\big stays in the formula", function()
	checkTree("\\left x + 1 \\right)", "⟦ [/x/ + 1] )⟧", 1)
	checkTree("\\left 12 \\right) y", "[⟦ 12 )⟧ /y/]", 1)
	checkTree("\\big x", "[ord*1.2 /x/]", 1)
	checkTree("\\left - x \\right)", "⟦ [− /x/] )⟧", 1)
	checkTree("\\left( a \\middle = b \\right + c", "[⟦( /a/ ¦ [= /b/] ⟧ + /c/]", 2)
	checkTree("\\left ∑_i x \\right)", "⟦ [∑_/i/ /x/] )⟧", 1)
	checkTree("\\big + x", "[ord*1.2 + /x/]", 1)
	checkTree("\\big * x", "[ord*1.2 * /x/]", 1)
	checkTree("\\big ⟦ x", "[ord*1.2 ⟦ /x/]", 1)
	checkTree("\\big^2", "ord*1.2^2", 1)
	checkTree("\\left( a \\middle b \\right c", "[⟦( /a/ ¦ /b/ ⟧ /c/]", 2)
	checkTree("\\left{x}\\right}", "⟦ /x/ ⟧", 3)
	checkTree("\\left \\frac{a}{b} \\right)", "⟦ (/a/)/(/b/) )⟧", 1)
	checkTree("\\left \\begin{matrix} a \\end{matrix} \\right)", "⟦ ⟪/a/⟫ )⟧", 1)
	checkTree("\\big\\left( x \\right)", "[ord*1.2 ⟦( /x/ )⟧]", 1)
	checkTree("\\left\\foo a \\right)", "⟦ [<\\foo> /a/] )⟧", 1)
	for _, sign in { "%", "_", "&", "#", "$" } do
		checkTree(`\\left\\{sign} a \\right)`, `⟦ [{sign} /a/] )⟧`, 1)
	end
	assertEq(MathParser.parse("\\big x").errors[1], "Expected delimiter at position 6", "message")
end)

runTest("malformed: \\middle without \\left", function()
	checkTree("a \\middle| b", "[/a/ | /b/]", 1)
	checkTree("x^\\middle", "/x/^", 2)
	checkTree("\\left( {a \\middle| b} \\right)", "[⟦( /a/ ¦| /b/ ⟧ )]", 4)
end)

runTest("commands: names that take their subscript below them", function()
	for name in string.gmatch("lim max min sup inf det gcd Pr", "%a+") do
		checkTree("\\" .. name .. "_x", name .. ":auto_/x/", 0)
	end
	checkTree("\\limsup_x \\liminf", "[lim sup:auto_/x/ lim inf:auto]", 0)
	checkTree("\\operatorname*{arg\\,max}_x", "arg max:auto_/x/", 0)
	checkTree("\\operatorname{arg}_x \\sin_x", "[arg_/x/ sin_/x/]", 0)
	checkTree("\\text*{a}", "[ * /a/]", 1)
end)

runTest("commands: \\limits and \\nolimits choose where an operator's scripts go", function()
	checkTree("\\sum\\limits_i^n", "∑:always^/n/_/i/", 0)
	checkTree("\\sum_i\\nolimits^n", "∑:never^/n/_/i/", 0)
	checkTree("\\int\\limits_0^1 x", "[∫:always^1_0 /x/]", 0)
	checkTree("\\lim\\nolimits_x", "lim:never_/x/", 0)
	checkTree("\\sin\\limits_x", "sin:always_/x/", 0)
	checkTree("\\sum\\nolimits\\limits", "∑:always", 0)
	checkTree("x\\limits_2", "[/x/ []_2]", 1)
	checkTree("\\nolimits x", "[[] /x/]", 1)
	-- An operator that isn't supported is no operator here, so this is listed although LaTeX accepts it.
	assertEq(
		table.concat(MathParser.parse("\\bigoplus\\limits_i").errors, "; "),
		"\\limits without an operator at position 10",
		"\\limits after an operator that isn't supported"
	)
end)

runTest("commands: \\displaystyle and \\textstyle mark the rest of their row", function()
	checkTree("\\textstyle x", "[text /x/]", 0)
	checkTree("\\frac{\\displaystyle x}{2}", "([display /x/])/(2)", 0)
	checkTree("{\\displaystyle} x", "[[display] /x/]", 0)
end)

runTest("valid: a big operator is the same typed or as a command", function()
	local operators: { [string]: string } = {
		sum = "∑",
		prod = "∏",
		int = "∫",
		iint = "∬",
		iiint = "∭",
		oint = "∮",
		bigcup = "⋃",
		bigcap = "⋂",
	}
	for name, symbol in operators do
		checkTree("\\" .. name .. "_1^2 x", "[" .. symbol .. "^2_1 /x/]", 0)
		checkTree(symbol .. "_1^2 x", "[" .. symbol .. "^2_1 /x/]", 0)
	end
end)

runTest("valid: a Greek letter is the same typed or as a command", function()
	local letters: { [string]: string } = { ["\\mu"] = "μ", ["\\varphi"] = "φ", ["\\Delta"] = "Δ" }
	for command, letter in letters do
		for _, rest in { " x", "^2", "_{i}" } do
			checkTree(letter .. rest, show(MathParser.parse(command .. rest).ast), 0)
		end
		checkTree("x^" .. letter, show(MathParser.parse("x^" .. command).ast), 0)
		checkTree(
			"\\mathrm{" .. letter .. "m}",
			show(MathParser.parse("\\mathrm{" .. command .. " m}").ast),
			0
		)
	end
	checkTree("μ", "/μ/", 0)
	checkTree("\\mathrm{μm}", "μm", 0)
end)

runTest("valid: braces end an operator, so a script after them is not one of its limits", function()
	checkTree("{\\sum_i x}^2", "[∑_/i/ /x/]^2", 0)
	checkTree("{\\sum_i^n}^2", "[∑^/n/_/i/]^2", 0)
	checkTree("{\\bigl(} {\\left(x\\right)}", "[[open(*1.2] [⟦( /x/ )⟧]]", 0)
end)

runTest("valid: the braces of \\mathrm end what other braces end", function()
	checkTree("\\mathrm{\\displaystyle} x", "[[display] /x/]", 0)
	checkTree("\\mathrm{\\sum_a^b} x", "[[∑^b_a] /x/]", 0)
	checkTree("\\mathrm{\\sum}_i", "[∑]_/i/", 0)
	checkTree("\\mathrm{\\lim}_x", "[lim:auto]_/x/", 0)
	checkTree("\\mathrm{\\langle} \\mathrm{\\left(x\\right)}", "[[open⟨*1] [⟦( x )⟧]]", 0)
	checkTree("\\mathrm{kg}_1 \\mathrm{x}^2", "[kg_1 x^2]", 0)
end)

runTest("valid: cells of a matrix and of cases", function()
	checkTree("\\begin{pmatrix} 1 & 2 \\\\ 3 \\end{pmatrix}", "()⟪1 & 2 ; 3⟫", 0)
	checkTree("\\begin{matrix} a & \\\\ & b \\end{matrix}", "⟪/a/ & [] ; [] & /b/⟫", 0)
	checkTree("\\begin{cases} 1 & x > 0 \\\\ 0 \\end{cases}", "{left⟪1 & [/x/ > 0] ; 0⟫", 0)
	checkTree("\\begin{pmatrix}\\end{pmatrix}", "()⟪⟫", 0)
	assertEq(
		MathParser.parse("\\begin{matrix}\\right) a\\end{matrix}").errors[1],
		"Unexpected token '\\right' in matrix at position 15",
		"message"
	)
end)

runTest("valid: the length after \\\\ is read and has no effect", function()
	for _, length in { "[4pt]", "[0.5em]", "[-2pt]", "[ 1.5 ex ]" } do
		checkTree("\\begin{matrix} a \\\\" .. length .. " b \\end{matrix}", "⟪/a/ ; /b/⟫", 0)
	end
	checkTree("\\begin{matrix} a \\\\ [b] \\end{matrix}", "⟪/a/ ; [[ /b/ ]]⟫", 0)
	checkTree("\\begin{matrix} a \\\\[b] \\end{matrix}", "⟪/a/ ; [[ /b/ ]]⟫", 0)
end)

runTest("valid: a prime is a superscript, as in LaTeX", function()
	checkTree("f'(x) + y''", "[/f/^′ ( /x/ ) + /y/^[′ ′]]", 0)
	checkTree("f^{\\prime}", "/f/^′", 0)
	checkTree("f′", "/f/^′", 0)
	checkTree("f'_1 + f_1'", "[/f/^′_1 + /f/^′_1]", 0)
	checkTree("x'^2", "/x/^[′ 2]", 0)
	checkTree("\\left( x \\right)'", "⟦( /x/ )⟧^′", 0)
	checkTree("\\mathrm{kg'}", "kg^′", 0)
	checkTree("'x", "[[]^′ /x/]", 0)
	checkTree("x^'", "/x/^′", 0)
	checkTree("\\text{don't}", "don't", 0)
end)

runTest("malformed: trailing backslash", function()
	assertTrue(#MathParser.parse("x + \\").errors >= 1, "expected trailing backslash error")
end)

runTest("malformed: unclosed brace group", function()
	local res = MathParser.parse("\\frac{a + b}{c")
	assertTrue(#res.errors >= 1, "expected unclosed brace error")
	assertEq(res.ast.kind, "Frac", "still produces Frac node")
end)

runTest("malformed: a token that ends nothing is reported, and what follows it is still read", function()
	checkTree("x + 1}", "[/x/ + 1]", 1)
	checkTree("a } b } c", "[/a/ /b/ /c/]", 2)
	checkTree("x = 1 \\\\ y = 2", "[/x/ = 1 /y/ = 2]", 1)
	checkTree("a & {b & c}", "[/a/ /b/ /c/]", 4)
	checkTree("a \\right) b", "[/a/ ) /b/]", 1)
	checkTree("a \\end{pmatrix} b", "[/a/ /b/]", 1)
	local tokens: { [string]: string } =
		{ ["x\\\\[4pt]y"] = "\\\\[4pt]", ["x\\right)"] = "\\right", ["x&"] = "&" }
	for tex, token in tokens do
		assertEq(MathParser.parse(tex).errors[1], "Unexpected token '" .. token .. "' at position 2", tex)
	end
end)

runTest("malformed: missing arguments on frac", function()
	local resNone = MathParser.parse("\\frac")
	assertTrue(#resNone.errors >= 2, "expected 2 missing-arg errors")
	assertEq(resNone.ast.kind, "Frac", "produces Frac safely")

	local resOne = MathParser.parse("\\frac{a}")
	assertTrue(#resOne.errors >= 1, "expected missing denominator error")
end)

runTest("malformed: a missing argument leaves the end of its group alone", function()
	checkTree("\\frac{x^}{2} + y", "[(/x/^)/(2) + /y/]", 1)
	checkTree("{\\mathrm} + y", "[[] + /y/]", 1)
	checkTree("\\frac{\\frac{1}}{2} + y", "[((1)/())/(2) + /y/]", 1)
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

runTest("malformed: leading superscript and subscript without base", function()
	assertTrue(#MathParser.parse("^2").errors >= 1, "expected unexpected ^ error")
	assertTrue(#MathParser.parse("_i").errors >= 1, "expected unexpected _ error")
end)

runTest("malformed: a script without a base is reported but still drawn as a script", function()
	checkTree("^{14}C", "[[]^14 /C/]", 1)
	checkTree("a{_i^2 b}", "[/a/ [[]^2_/i/ /b/]]", 1)
	checkTree("a + _i^2 b", "[/a/ +^2_/i/ /b/]", 0)
	checkTree("{}^{14}C", "[[]^14 /C/]", 0)
end)

runTest("malformed: a second superscript or subscript is reported, and both are drawn", function()
	checkTree("x^2^3", "/x/^[2 3]", 1)
	checkTree("a_1_2", "/a/_[1 2]", 1)
	checkTree("x^2'", "/x/^[2 ′]", 1)
	checkTree("x'^2^3", "/x/^[′ 2 3]", 1)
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

runTest("malformed: a matrix without its \\end says so, wherever it stops", function()
	local missing = "Missing \\end{pmatrix} for \\begin at position 1"
	local unclosed = {
		"\\begin{pmatrix}",
		"\\begin{pmatrix} a",
		"\\begin{pmatrix} a &",
		"\\begin{pmatrix} a \\\\",
		"\\begin{pmatrix} a & b \\\\ c",
	}
	for _, tex in unclosed do
		local res = MathParser.parse(tex)
		assertEq(table.concat(res.errors, "; "), missing, "errors of " .. tex)
		assertEq(res.ast.kind, "Matrix", "node of " .. tex)
	end
end)

runTest("malformed: a matrix without its \\end leaves the } of the group around it", function()
	checkTree("\\frac{\\begin{matrix} a & b}{c}", "(⟪/a/ & /b/⟫)/(/c/)", 1)
	assertEq(
		MathParser.parse("\\frac{\\begin{matrix} a & b}{c}").errors[1],
		"Missing \\end{matrix} for \\begin at position 7",
		"message"
	)
	checkTree("x^{\\begin{pmatrix} a \\\\ b} + y", "[/x/^()⟪/a/ ; /b/⟫ + /y/]", 1)
	checkTree("{\\begin{matrix} {a} & b} c", "[⟪/a/ & /b/⟫ /c/]", 1)
	-- One group around two matrices ends both.
	assertEq(
		table.concat(MathParser.parse("{\\begin{pmatrix} \\begin{matrix} a } z").errors, "; "),
		"Missing \\end{matrix} for \\begin at position 18; Missing \\end{pmatrix} for \\begin at position 2",
		"two matrices in one group"
	)
	-- The price of the rule: inside a group, an extra } ends a matrix that has its \end too.
	assertEq(
		MathParser.parse("\\frac{\\begin{matrix} a } & b \\end{matrix}}{c}").errors[1],
		"Missing \\end{matrix} for \\begin at position 7",
		"an extra } in a matrix inside a group"
	)
end)

runTest("malformed: a matrix without its \\end stops at the } of its group, wherever it stops", function()
	for _, body in { "", " a", " a &", " a \\\\", " a & b \\\\ c" } do
		local tex = "{\\begin{pmatrix}" .. body .. "} z"
		local res = MathParser.parse(tex)
		assertEq(
			table.concat(res.errors, "; "),
			"Missing \\end{pmatrix} for \\begin at position 2",
			"errors of " .. tex
		)
		local row = res.ast :: MathParser.RowNode
		assertEq(row.kind, "Row", "node of " .. tex)
		assertEq(#row.children, 2, "the matrix and the z of " .. tex)
		assertEq(row.children[1].kind, "Matrix", "first part of " .. tex)
	end
end)

runTest("malformed: only the innermost group ends a matrix without its \\end", function()
	checkTree("\\frac{x^{\\begin{matrix} a}}{b}", "(/x/^⟪/a/⟫)/(/b/)", 1)
	assertEq(
		MathParser.parse("\\frac{x^{\\begin{matrix} a}}{b}").errors[1],
		"Missing \\end{matrix} for \\begin at position 10",
		"message"
	)
end)

-- Only a } ends a matrix without its \end. A \right doesn't, because a \right in a matrix is far more often a stray
-- one in a matrix that has its \end, and taking it for the end would cost that matrix its other rows.
runTest(
	"malformed: a matrix without its \\end inside \\left...\\right runs to the end of the input",
	function()
		local res = MathParser.parse("\\left(\\begin{matrix}a\\right)+b")
		assertEq(
			table.concat(res.errors, "; "),
			"Unexpected token '\\right' in matrix at position 22; "
				.. "Missing \\end{matrix} for \\begin at position 7; "
				.. "Missing matching \\right for \\left at position 1",
			"errors"
		)
	end
)

runTest("malformed: a stray \\right in a matrix costs the matrix no row", function()
	checkTree(
		"\\left(\\begin{matrix}\\left[ a & b \\right] \\\\ c & d\\end{matrix}\\right)",
		"⟦( ⟪⟦[ /a/ ⟧ & /b/ & ] ; /c/ & /d/⟫ )⟧",
		2
	)
	checkTree(
		"\\left(\\begin{matrix}a \\right] & b \\\\ c\\end{matrix}\\right)",
		"⟦( ⟪/a/ & ] & /b/ ; /c/⟫ )⟧",
		1
	)
	checkTree("{\\begin{matrix}a \\right] & b \\\\ c\\end{matrix}}", "⟪/a/ & ] & /b/ ; /c/⟫", 1)
end)

-- A ] is ordinary inside a matrix too, as in an interval, so this matrix also runs to the end of the input.
runTest("malformed: a matrix without its \\end in the index of a root is the first error", function()
	assertEq(
		MathParser.parse("\\sqrt[\\begin{matrix}a]{x}").errors[1],
		"Missing \\end{matrix} for \\begin at position 7",
		"message"
	)
end)

runTest("valid: braces and brackets inside a matrix that has its \\end don't end it", function()
	local wellFormed = {
		"\\begin{pmatrix} \\begin{matrix} a \\end{matrix} & b \\end{pmatrix}",
		"\\frac{\\begin{matrix} {a} & b \\end{matrix}}{c}",
		"{\\begin{matrix} \\{ a \\} & x^{2} \\end{matrix}}",
		"\\left[ \\begin{matrix} \\left( a \\right) & b \\end{matrix} \\right]",
		"\\left\\{ \\begin{matrix} a \\\\ b \\end{matrix} \\right.",
	}
	for _, tex in wellFormed do
		assertEq(table.concat(MathParser.parse(tex).errors, "; "), "", "errors of " .. tex)
	end
end)

runTest("malformed: with no group open, a } inside a matrix is skipped and the matrix goes on", function()
	-- The } ends its cell, so an empty one follows it.
	checkTree("\\begin{pmatrix} a } & b \\end{pmatrix}", "()⟪/a/ & [] & /b/⟫", 1)
	assertEq(
		MathParser.parse("\\begin{pmatrix} a } & b \\end{pmatrix}").errors[1],
		"Unexpected token '}' in pmatrix at position 19",
		"message"
	)
	-- A group that ended before the matrix is not open around it, even one without its }. \left...\right and the [ ]
	-- of a root are no groups.
	assertEq(
		table.concat(MathParser.parse("{a} \\begin{pmatrix} a } & b \\end{pmatrix}").errors, "; "),
		"Unexpected token '}' in pmatrix at position 23",
		"after a closed group"
	)
	local afterBroken = MathParser.parse("{a & b} \\begin{pmatrix} a } & b \\end{pmatrix}").errors
	assertEq(
		afterBroken[#afterBroken],
		"Unexpected token '}' in pmatrix at position 27",
		"after a group without its }"
	)
	assertEq(
		table.concat(MathParser.parse("\\left(\\begin{matrix} a } & b \\end{matrix}\\right)").errors, "; "),
		"Unexpected token '}' in matrix at position 24",
		"inside \\left...\\right"
	)
	assertEq(
		table.concat(MathParser.parse("\\sqrt[\\begin{matrix} a } & b \\end{matrix}]{x}").errors, "; "),
		"Unexpected token '}' in matrix at position 24",
		"in the index of a root"
	)
end)

runTest("malformed: \\end without a name, or with an empty one", function()
	local res = MathParser.parse("\\begin{pmatrix} a \\end")
	assertEq(table.concat(res.errors, "; "), "Expected environment name after \\end at position 19", "errors")
	assertEq(res.ast.kind, "Matrix", "node")
	local empty = MathParser.parse("\\begin{pmatrix} a \\end{}")
	assertEq(
		table.concat(empty.errors, "; "),
		"Mismatched environment \\end{} for \\begin{pmatrix} at position 1",
		"errors of an empty name"
	)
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

runTest("malformed: code inside \\text is reported, and shown as it was written", function()
	checkTree("\\text{a \\textbf{b {c}} d}", "a \\textbf{b {c}} d", 1)
	checkTree("\\text{\\foo{x} {y}z}", "\\foo{x} {y}z", 1)
	checkTree("\\operatorname{\\foo x}", "\\foox", 1)
	checkTree("\\text{a \\\\ b}", "a \\\\ b", 1)
	checkTree("\\text{if $x > 0$}", "if $x > 0$", 2)
	assertEq(
		MathParser.parse("\\text{a \\textbf{b}}").errors[1],
		"Unsupported command '\\textbf' inside \\text at position 9",
		"message"
	)
	checkTree("\\mbox{if $x$ \\foo}", "<\\mbox{if $x$ \\foo}>", 0)
	checkTree("\\begin{pmatrix\\foo} a", "<\\begin{pmatrix\\foo} a>", 1)
end)

runTest("malformed: dollar signs around a formula are reported", function()
	checkTree("$x$", "[$ /x/ $]", 2)
	checkTree("\\$5", "[$ 5]", 0)
	assertEq(MathParser.parse("x$").errors[1], "Unexpected token '$' at position 2", "message")
end)

runTest("malformed: unclosed unsupported environment", function()
	local res = MathParser.parse("\\begin{aligned} 1 & 2")
	assertTrue(#res.errors >= 1, "expected missing \\end error")
	assertEq((res.ast :: MathParser.FallbackNode).rawTex, "\\begin{aligned} 1 & 2", "keeps what was written")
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
		"\\begin{pmatrix} x^2 & \\customop + 1 \\\\ \\frac{1}{2} & \\begin{aligned} 1 & x > 0 \\\\ 0 & x \\le 0 \\end{aligned} \\end{pmatrix}"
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
	assertTrue(string.find(cell22.rawTex, "\\begin{aligned}", 1, true) ~= nil, "aligned begin preserved")
	assertTrue(string.find(cell22.rawTex, "\\end{aligned}", 1, true) ~= nil, "aligned end preserved")
	assertTrue(string.find(cell22.rawTex, "\\\\", 1, true) ~= nil, "inner rowsep preserved")
	assertTrue(string.find(cell22.rawTex, "&", 1, true) ~= nil, "inner colsep preserved")
end)

runTest("fallback: rawTex is an exact copy of the source", function()
	local env = "\\begin{aligned} 1 & x \\le y \\\\ 0 & \\text{else} \\end{aligned}"
	local res = MathParser.parse("f = " .. env .. " + 1")
	assertEq(#res.errors, 0, "error count")
	local children = (res.ast :: MathParser.RowNode).children
	assertEq(#children, 5, "f, =, environment, +, 1")
	assertEq((children[3] :: MathParser.FallbackNode).rawTex, env, "rawTex")
end)

runTest("fallback: nested environments with the same name stay whole", function()
	local env = "\\begin{aligned} \\begin{aligned} a \\end{aligned} & b \\end{aligned}"
	local res = MathParser.parse(env)
	assertEq(#res.errors, 0, "error count")
	assertEq((res.ast :: MathParser.FallbackNode).rawTex, env, "rawTex")
end)

runTest("fallback: unsupported commands keep their brace arguments", function()
	local res = MathParser.parse("\\overline{A B} + \\overset{n}{k}")
	assertEq(#res.errors, 0, "error count")
	local children = (res.ast :: MathParser.RowNode).children
	assertEq(#children, 3, "overline, +, overset")
	assertEq((children[1] :: MathParser.FallbackNode).rawTex, "\\overline{A B}", "one argument")
	assertEq((children[3] :: MathParser.FallbackNode).rawTex, "\\overset{n}{k}", "two arguments")
end)

runTest("valid: roots, brackets, operators and matrices keep their source", function()
	local constructs: { [string]: string } = {
		["\\sqrt{x + 1}"] = "Sqrt",
		["\\sqrt[3] x"] = "Sqrt",
		["\\left( \\frac{a}{b} \\right]"] = "Delim",
		["\\int"] = "BigOp",
		["\\sum_{i = 1}^{n}"] = "BigOp",
		["\\begin{pmatrix} 1 & 2 \\\\ 3 & 4 \\end{pmatrix}"] = "Matrix",
	}
	for tex, kind in constructs do
		local children = (MathParser.parse("a + " .. tex .. " + b").ast :: MathParser.RowNode).children
		assertEq(#children, 5, tex .. " child count")
		assertEq(children[3].kind, kind, tex .. " kind")
		assertEq((children[3] :: any).rawTex, tex, tex .. " rawTex")
	end

	local children = (MathParser.parse("\\sum^12").ast :: MathParser.RowNode).children
	assertEq((children[1] :: any).rawTex, "\\sum^1", "an unbraced limit is one digit")
	assertEq((children[2] :: MathParser.GlyphNode).text, "2", "second digit")
end)

runTest("fallback: a backslash takes the whole character after it", function()
	for _, character in { "é", "→", "😀" } do
		checkTree("\\" .. character .. " + 1", "[<\\" .. character .. "> + 1]", 0)
	end
end)

runTest("fallback: a backslash in front of a typed letter, operator or bracket is not that sign", function()
	for _, character in { "π", "Σ", "∑", "⟨" } do
		checkTree("\\" .. character .. " + 1", "[<\\" .. character .. "> + 1]", 0)
	end
	checkTree("\\mathrm{a\\μ m}", "[a <\\μ> m]", 0)
end)

runTest("safety: max recursion depth prevents stack overflow", function()
	local deep = string.rep("{", 40) .. "x" .. string.rep("}", 40)
	assertTrue(#MathParser.parse(deep, { maxDepth = 8 }).errors >= 1, "expected max depth error")
end)

-- What opens and closes one level.
local nestings: { [string]: { string } } = {
	fractions = { "\\frac{1}{1+", "}" },
	scripts = { "x^{", "}" },
	roots = { "\\sqrt{", "}" },
	groups = { "{", "}" },
	brackets = { "\\left(", "\\right)" },
	matrices = { "\\begin{matrix}", "\\end{matrix}" },
}
for name, around in nestings do
	runTest("safety: 16 nested " .. name .. " are read, and what follows deeper ones too", function()
		local function nested(levels: number): string
			return string.rep(around[1], levels) .. "x" .. string.rep(around[2], levels) .. "+q"
		end
		assertEq(#MathParser.parse(nested(16)).errors, 0, "16 levels")

		for _, levels in { 17, 25 } do
			local res = MathParser.parse(nested(levels))
			assertEq(#res.errors, if name == "fractions" then 2 else 1, levels .. " levels")
			assertTrue(string.find(res.errors[1], "position %d+$") ~= nil, "error position")
			local children = (res.ast :: MathParser.RowNode).children
			assertEq(#children, 3, "child count")
			assertEq(show(children[3]), "/q/", "after the nesting")
		end
	end)
end

runTest("safety: brackets and matrices that are too deep are skipped as a whole", function()
	local trees: { [string]: string } = {
		["\\left( \\left[ {a} \\right] + b \\right) + c"] = "[⟦( [<\\left[ {a} \\right]> + /b/] )⟧ + /c/]",
		["{\\left\\{ \\left( a \\right) \\right. + b}"] = "[<\\left\\{ \\left( a \\right) \\right.> + /b/]",
		["{\\begin{cases} a & \\begin{matrix} b \\end{matrix} \\\\ c \\end{cases} d}"] = "[<\\begin{cases} a & \\begin{matrix} b \\end{matrix} \\\\ c \\end{cases}> /d/]",
		["{\\left( a} + b"] = "[<\\left( a> + /b/]",
		["{\\begin{matrix} a} + b"] = "[<\\begin{matrix} a> + /b/]",
	}
	for tex, tree in trees do
		local res = MathParser.parse(tex, { maxDepth = 1 })
		assertEq(show(res.ast), tree, tex)
		assertEq(#res.errors, 1, tex .. " error count")
	end
end)

runTest("safety: an argument without braces can be too deep as well", function()
	local res = MathParser.parse("x^2+y", { maxDepth = 0 })
	assertEq(show(res.ast), "[/x/^<2> + /y/]", "tree")
	assertEq(#res.errors, 1, "error count")
end)

runTest("safety: the default limits stop endless input", function()
	local pieces =
		{ "{", "x^{", "\\frac{", "\\left(", "\\sqrt", "\\mathrm", "\\begin{pmatrix}", "x", "\\binom{" }
	for _, piece in { "\\left(\\middle|", "\\middle|", "\\left", "\\sum_{", "\\limits", "\\textstyle{" } do
		table.insert(pieces, piece)
	end
	for _, piece in pieces do
		local res = MathParser.parse(string.rep(piece, 30000))
		assertTrue(#res.errors > 0, piece .. " with both limits")
		res = MathParser.parse(string.rep(piece, 30000), { maxTokens = 1e9 })
		assertTrue(#res.errors > 0 or piece == "x", piece .. " with only the depth limit")
	end
	local children = (MathParser.parse(string.rep("x", 600)).ast :: MathParser.RowNode).children
	assertEq(#children, 512, "tokens read")
end)

runTest("safety: a limit that is NaN counts as left out, and math.huge means no limit", function()
	local nan = 0 / 0
	local deep = string.rep("{", 40) .. "x" .. string.rep("}", 40)
	local long = string.rep("x", 600)
	assertEq(#MathParser.parse(deep, { maxDepth = nan }).errors, 1, "maxDepth NaN")
	assertEq(#MathParser.parse(long, { maxTokens = nan }).errors, 1, "maxTokens NaN")
	assertEq(#MathParser.parse(deep, { maxDepth = math.huge }).errors, 0, "maxDepth math.huge")
	assertEq(#MathParser.parse(long, { maxTokens = math.huge }).errors, 0, "maxTokens math.huge")
end)

runTest("safety: max token limit truncates oversized input cleanly", function()
	local longExpr = string.rep("x+", 200) .. "x"
	assertTrue(#MathParser.parse(longExpr, { maxTokens = 50 }).errors >= 1, "expected token limit error")
end)

runTest("safety: space behind the last token that fits is not over the limit", function()
	for _, space in { " ", "\n", " \t\r\n " } do
		local errors = MathParser.parse("a+b" .. space, { maxTokens = 3 }).errors
		assertEq(#errors, 0, string.format("%q", space))
	end
	local errors = MathParser.parse("a+b  c", { maxTokens = 3 }).errors
	assertEq(table.concat(errors, "; "), "Token limit (3) exceeded at position 6", "the first one lost")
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
