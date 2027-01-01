--!strict
-- Layer 1: Pure-Luau LaTeX math-subset tokenizer and recursive-descent parser.

export type GlyphStyle = "normal" | "italic" | "op"

-- Where the scripts of an operator go. "always" is above and below it and "never" is beside it. "auto" is above and
-- below in a formula of its own, and beside it inside a fraction, a matrix or a script.
export type Limits = "auto" | "always" | "never"

export type RowNode = { kind: "Row", children: { AstNode } }
-- `limits` is for function names, and "never" if it's left out.
export type GlyphNode = { kind: "Glyph", text: string, style: GlyphStyle, limits: Limits? }
-- `bar` is false in \binom, whose two parts have no line between them.
export type FracNode = { kind: "Frac", num: AstNode, den: AstNode, bar: boolean? }
export type SqrtNode = { kind: "Sqrt", index: AstNode?, body: AstNode, rawTex: string? }
export type ScriptNode = { kind: "Script", base: AstNode, sup: AstNode?, sub: AstNode? }
-- `rest` has one entry for each \middle: the bracket, and what follows it up to the next one.
export type DelimNode = {
	kind: "Delim",
	left: string,
	right: string,
	body: AstNode,
	rest: { { symbol: string, body: AstNode } }?,
	rawTex: string?,
}
-- A bracket on its own, such as \lfloor or \big(. `size` is its height compared to a bracket in the text, and `side`
-- says what is next to it: the start or end of some content, or neither.
export type BracketSide = "open" | "close" | "rel" | "ord"
export type BracketNode = { kind: "Bracket", symbol: string, size: number, side: BracketSide }
-- If `limits` is left out, it's "never" for integrals and "auto" for the others.
export type BigOpNode = {
	kind: "BigOp",
	symbol: string,
	lower: AstNode?,
	upper: AstNode?,
	limits: Limits?,
	rawTex: string?,
}
-- \displaystyle or \textstyle. It counts for what follows it in its row and draws nothing.
export type StyleNode = { kind: "Style", style: "display" | "text" }
-- `delim` is the bracket on the left and the one on the right, or only the left one in cases. Columns are centred
-- unless `align` says otherwise.
export type MatrixNode = {
	kind: "Matrix",
	rows: { { AstNode } },
	delim: string?,
	align: "left"?,
	rawTex: string?,
}
export type FallbackNode = { kind: "Fallback", rawTex: string, reason: string }

export type AstNode =
	| RowNode
	| GlyphNode
	| FracNode
	| SqrtNode
	| ScriptNode
	| DelimNode
	| BracketNode
	| BigOpNode
	| MatrixNode
	| StyleNode
	| FallbackNode

export type ParseOptions = {
	maxDepth: number?,
	maxTokens: number?,
}

export type ParseResult = {
	ast: AstNode,
	errors: { string },
}

type TokenKind =
	| "command"
	| "number"
	| "ident"
	| "symbol"
	| "lbrace"
	| "rbrace"
	| "lbrack"
	| "rbrack"
	| "sup"
	| "sub"
	| "amp"
	| "rowsep"
	| "eof"

type Token = {
	kind: TokenKind,
	value: string,
	pos: number, -- first byte in the source
	last: number, -- last byte in the source
}

type ParserState = {
	source: string,
	tokens: { Token },
	index: number,
	readTo: number, -- last byte of the source that was read
	depth: number,
	maxDepth: number,
	openGroups: number, -- {...} groups that are open around what is being read
	upright: boolean, -- inside \mathrm
	errors: { string },
}

local DEFAULT_MAX_DEPTH = 16
local DEFAULT_MAX_TOKENS = 512

local GREEK_AND_SYMBOLS: { [string]: { text: string, style: GlyphStyle } } = {
	alpha = { text = "α", style = "italic" },
	beta = { text = "β", style = "italic" },
	gamma = { text = "γ", style = "italic" },
	delta = { text = "δ", style = "italic" },
	epsilon = { text = "ϵ", style = "italic" },
	varepsilon = { text = "ε", style = "italic" },
	zeta = { text = "ζ", style = "italic" },
	eta = { text = "η", style = "italic" },
	theta = { text = "θ", style = "italic" },
	vartheta = { text = "ϑ", style = "italic" },
	iota = { text = "ι", style = "italic" },
	kappa = { text = "κ", style = "italic" },
	lambda = { text = "λ", style = "italic" },
	mu = { text = "μ", style = "italic" },
	nu = { text = "ν", style = "italic" },
	xi = { text = "ξ", style = "italic" },
	pi = { text = "π", style = "italic" },
	rho = { text = "ρ", style = "italic" },
	sigma = { text = "σ", style = "italic" },
	tau = { text = "τ", style = "italic" },
	upsilon = { text = "υ", style = "italic" },
	phi = { text = "ϕ", style = "italic" },
	varphi = { text = "φ", style = "italic" },
	chi = { text = "χ", style = "italic" },
	psi = { text = "ψ", style = "italic" },
	omega = { text = "ω", style = "italic" },

	Gamma = { text = "Γ", style = "normal" },
	Delta = { text = "Δ", style = "normal" },
	Theta = { text = "Θ", style = "normal" },
	Lambda = { text = "Λ", style = "normal" },
	Xi = { text = "Ξ", style = "normal" },
	Pi = { text = "Π", style = "normal" },
	Sigma = { text = "Σ", style = "normal" },
	Phi = { text = "Φ", style = "normal" },
	Psi = { text = "Ψ", style = "normal" },
	Omega = { text = "Ω", style = "normal" },

	pm = { text = "±", style = "normal" },
	mp = { text = "∓", style = "normal" },
	times = { text = "×", style = "normal" },
	div = { text = "÷", style = "normal" },
	cdot = { text = "·", style = "normal" },
	circ = { text = "∘", style = "normal" },
	ast = { text = "∗", style = "normal" },
	bullet = { text = "•", style = "normal" },
	land = { text = "∧", style = "normal" },
	wedge = { text = "∧", style = "normal" },
	lor = { text = "∨", style = "normal" },
	vee = { text = "∨", style = "normal" },
	setminus = { text = "∖", style = "normal" },
	le = { text = "≤", style = "normal" },
	leq = { text = "≤", style = "normal" },
	ge = { text = "≥", style = "normal" },
	geq = { text = "≥", style = "normal" },
	ne = { text = "≠", style = "normal" },
	neq = { text = "≠", style = "normal" },
	approx = { text = "≈", style = "normal" },
	equiv = { text = "≡", style = "normal" },
	sim = { text = "∼", style = "normal" },
	simeq = { text = "≃", style = "normal" },
	cong = { text = "≅", style = "normal" },
	propto = { text = "∝", style = "normal" },
	ll = { text = "≪", style = "normal" },
	gg = { text = "≫", style = "normal" },
	mid = { text = "∣", style = "normal" },
	parallel = { text = "∥", style = "normal" },
	perp = { text = "⊥", style = "normal" },
	therefore = { text = "∴", style = "normal" },
	because = { text = "∵", style = "normal" },
	to = { text = "→", style = "normal" },
	rightarrow = { text = "→", style = "normal" },
	leftarrow = { text = "←", style = "normal" },
	leftrightarrow = { text = "↔", style = "normal" },
	uparrow = { text = "↑", style = "normal" },
	downarrow = { text = "↓", style = "normal" },
	Rightarrow = { text = "⇒", style = "normal" },
	Leftarrow = { text = "⇐", style = "normal" },
	Leftrightarrow = { text = "⇔", style = "normal" },
	implies = { text = "⇒", style = "normal" },
	iff = { text = "⇔", style = "normal" },
	infty = { text = "∞", style = "normal" },
	partial = { text = "∂", style = "normal" },
	nabla = { text = "∇", style = "normal" },
	forall = { text = "∀", style = "normal" },
	exists = { text = "∃", style = "normal" },
	["in"] = { text = "∈", style = "normal" },
	notin = { text = "∉", style = "normal" },
	ni = { text = "∋", style = "normal" },
	subset = { text = "⊂", style = "normal" },
	subseteq = { text = "⊆", style = "normal" },
	supset = { text = "⊃", style = "normal" },
	supseteq = { text = "⊇", style = "normal" },
	cup = { text = "∪", style = "normal" },
	cap = { text = "∩", style = "normal" },
	emptyset = { text = "∅", style = "normal" },
	varnothing = { text = "∅", style = "normal" },
	neg = { text = "¬", style = "normal" },
	lnot = { text = "¬", style = "normal" },
	angle = { text = "∠", style = "normal" },
	triangle = { text = "△", style = "normal" },
	prime = { text = "′", style = "normal" },
	hbar = { text = "ℏ", style = "normal" },
	ell = { text = "ℓ", style = "normal" },
	dots = { text = "…", style = "normal" },
	ldots = { text = "…", style = "normal" },
	cdots = { text = "⋯", style = "normal" },
	vdots = { text = "⋮", style = "normal" },
	ddots = { text = "⋱", style = "normal" },
	degree = { text = "°", style = "normal" },
}
-- The ones that slant like other letters.
local GREEK_LETTERS: { [string]: boolean } = {}
for _, symbol in GREEK_AND_SYMBOLS do
	if symbol.style == "italic" then
		GREEK_LETTERS[symbol.text] = true
	end
end

local BIG_OPS: { [string]: string } = {
	sum = "∑",
	prod = "∏",
	int = "∫",
	iint = "∬",
	iiint = "∭",
	oint = "∮",
	bigcup = "⋃",
	bigcap = "⋂",
}
local TYPED_BIG_OPS: { [string]: boolean } = {}
for _, symbol in BIG_OPS do
	TYPED_BIG_OPS[symbol] = true
end

local UPRIGHT_FUNCS: { [string]: { text: string, limits: Limits? } } = {
	sin = { text = "sin" },
	cos = { text = "cos" },
	tan = { text = "tan" },
	cot = { text = "cot" },
	sec = { text = "sec" },
	csc = { text = "csc" },
	arcsin = { text = "arcsin" },
	arccos = { text = "arccos" },
	arctan = { text = "arctan" },
	sinh = { text = "sinh" },
	cosh = { text = "cosh" },
	tanh = { text = "tanh" },
	log = { text = "log" },
	ln = { text = "ln" },
	exp = { text = "exp" },
	mod = { text = "mod" },
	bmod = { text = "mod" },
	arg = { text = "arg" },
	deg = { text = "deg" },
	dim = { text = "dim" },
	hom = { text = "hom" },
	ker = { text = "ker" },
	-- The ones that LaTeX puts a subscript below.
	lim = { text = "lim", limits = "auto" },
	limsup = { text = "lim sup", limits = "auto" },
	liminf = { text = "lim inf", limits = "auto" },
	max = { text = "max", limits = "auto" },
	min = { text = "min", limits = "auto" },
	sup = { text = "sup", limits = "auto" },
	inf = { text = "inf", limits = "auto" },
	det = { text = "det", limits = "auto" },
	gcd = { text = "gcd", limits = "auto" },
	Pr = { text = "Pr", limits = "auto" },
}

local MATRIX_DELIMS: { [string]: string } = {
	matrix = "",
	pmatrix = "()",
	bmatrix = "[]",
	Bmatrix = "{}",
	vmatrix = "||",
	Vmatrix = "‖‖",
	cases = "{",
}

-- In the default font a space is a fifth of an em, so \quad (one em) is five of them.
local SPACE_COMMANDS: { [string]: string } = {
	[" "] = " ",
	[","] = " ",
	[";"] = " ",
	[":"] = " ",
	["!"] = "", -- a negative space in LaTeX
	quad = string.rep(" ", 5),
	qquad = string.rep(" ", 10),
}

-- Brackets that say which side they stand on.
local BRACKETS: { [string]: { symbol: string, side: BracketSide } } = {
	langle = { symbol = "⟨", side = "open" },
	rangle = { symbol = "⟩", side = "close" },
	lfloor = { symbol = "⌊", side = "open" },
	rfloor = { symbol = "⌋", side = "close" },
	lceil = { symbol = "⌈", side = "open" },
	rceil = { symbol = "⌉", side = "close" },
	lvert = { symbol = "|", side = "open" },
	rvert = { symbol = "|", side = "close" },
	lVert = { symbol = "‖", side = "open" },
	rVert = { symbol = "‖", side = "close" },
}
-- The same ones typed as characters. | and ‖ look the same on both sides, so they stay plain characters.
local TYPED_BRACKETS: { [string]: { symbol: string, side: BracketSide } } = {}
for _, bracket in BRACKETS do
	if bracket.symbol ~= "|" and bracket.symbol ~= "‖" then
		TYPED_BRACKETS[bracket.symbol] = bracket
	end
end

-- \big, \bigl, \bigr, \bigm and the three larger sizes of each.
local SIZED_BRACKETS: { [string]: { size: number, side: BracketSide } } = {}
for name, size in { big = 1.2, Big = 1.8, bigg = 2.4, Bigg = 3 } :: { [string]: number } do
	SIZED_BRACKETS[name] = { size = size, side = "ord" }
	SIZED_BRACKETS[name .. "l"] = { size = size, side = "open" }
	SIZED_BRACKETS[name .. "r"] = { size = size, side = "close" }
	SIZED_BRACKETS[name .. "m"] = { size = size, side = "rel" }
end

local ESCAPED_LITERALS: { [string]: string } = {
	["{"] = "{",
	["}"] = "}",
	lbrace = "{",
	rbrace = "}",
	lbrack = "[",
	rbrack = "]",
	vert = "|",
	Vert = "‖",
	["%"] = "%",
	["_"] = "_",
	["&"] = "&",
	["#"] = "#",
	["$"] = "$",
	["|"] = "‖",
}

-- The brackets that can follow \left, \middle, \right or \big, as characters and as commands. A dot stands for none.
local TYPED_DELIMITERS: { [string]: string } = { ["<"] = "⟨", [">"] = "⟩", ["."] = "" }
for _, code in utf8.codes("()[]/|‖⟨⟩⌊⌋⌈⌉") do
	TYPED_DELIMITERS[utf8.char(code)] = utf8.char(code)
end
local COMMAND_DELIMITERS: { [string]: string } = {}
for name, bracket in BRACKETS do
	COMMAND_DELIMITERS[name] = bracket.symbol
end
for _, name in { "{", "}", "lbrace", "rbrace", "lbrack", "rbrack", "|", "vert", "Vert" } do
	COMMAND_DELIMITERS[name] = ESCAPED_LITERALS[name]
end
-- LaTeX has these too, but RhoTeX can't draw them yet.
local OTHER_DELIMITERS = string.split(
	"uparrow downarrow updownarrow Uparrow Downarrow Updownarrow arrowvert Arrowvert bracevert backslash "
		.. "lgroup rgroup lmoustache rmoustache llbracket rrbracket ulcorner urcorner llcorner lrcorner",
	" "
)

local function tokenize(src: string, maxTokens: number, errors: { string }): { Token }
	local tokens: { Token } = {}
	local len = #src
	local i = 1

	local function push(kind: TokenKind, value: string, pos: number, last: number)
		table.insert(tokens, { kind = kind, value = value, pos = pos, last = last })
	end

	while i <= len do
		local ch = string.sub(src, i, i)

		if ch == " " or ch == "\t" or ch == "\n" or ch == "\r" then
			i += 1
		elseif #tokens >= maxTokens then
			table.insert(errors, string.format("Token limit (%d) exceeded at position %d", maxTokens, i))
			break
		elseif ch == "~" then
			-- In LaTeX a typed ~ is a space. The tilde relation is \sim.
			push("command", " ", i, i)
			i += 1
		elseif ch == "\\" then
			local startPos = i
			local nextCh = string.sub(src, i + 1, i + 1)
			if nextCh == "" then
				table.insert(errors, string.format("Trailing backslash at position %d", startPos))
				i += 1
			elseif nextCh == "\\" then
				-- \\[4pt] asks for more room below the row. Rows are evenly spaced here, so only \\ counts.
				local spacing = string.match(src, "^%[%s*%-?[%d%.]+%s*%a%a%s*%]", i + 2) or ""
				push("rowsep", "\\\\", startPos, startPos + 1 + #spacing)
				i += 2 + #spacing
			elseif string.match(nextCh, "^[A-Za-z]$") ~= nil then
				local name = string.match(src, "^([A-Za-z]+)", i + 1) :: string
				push("command", name, startPos, startPos + #name)
				i += 1 + #name
			else
				-- The whole character: \π is one command, although π is two bytes long.
				local character = string.match(src, "^" .. utf8.charpattern, i + 1) or nextCh
				push("command", character, startPos, startPos + #character)
				i += 1 + #character
			end
		elseif ch == "{" then
			push("lbrace", ch, i, i)
			i += 1
		elseif ch == "}" then
			push("rbrace", ch, i, i)
			i += 1
		elseif ch == "[" then
			push("lbrack", ch, i, i)
			i += 1
		elseif ch == "]" then
			push("rbrack", ch, i, i)
			i += 1
		elseif ch == "^" then
			push("sup", ch, i, i)
			i += 1
		elseif ch == "_" then
			push("sub", ch, i, i)
			i += 1
		elseif ch == "&" then
			push("amp", ch, i, i)
			i += 1
		elseif string.match(ch, "^[0-9]$") ~= nil then
			local num = string.match(src, "^([0-9]+%.?[0-9]*)", i) :: string
			push("number", num, i, i + #num - 1)
			i += #num
		elseif string.match(ch, "^[A-Za-z]$") ~= nil then
			push("ident", ch, i, i)
			i += 1
		else
			local utf8Char = string.match(src, "^" .. utf8.charpattern, i)
			if utf8Char ~= nil then
				push("symbol", utf8Char, i, i + #utf8Char - 1)
				i += #utf8Char
			else
				push("symbol", ch, i, i)
				i += 1
			end
		end
	end

	push("eof", "", len + 1, len)
	return tokens
end

local function peek(state: ParserState, offset: number?): Token
	local idx = state.index + (offset or 0)
	if idx > #state.tokens then
		return state.tokens[#state.tokens]
	end
	return state.tokens[idx]
end

local function consume(state: ParserState): Token
	local tok = peek(state, 0)
	if state.index < #state.tokens then
		state.index += 1
		state.readTo = tok.last
	end
	return tok
end

local function addError(state: ParserState, msg: string)
	table.insert(state.errors, msg)
end

local function addUnexpected(state: ParserState, tok: Token, place: string?)
	local written = string.sub(state.source, tok.pos, tok.last)
	addError(state, string.format("Unexpected token '%s'%s at position %d", written, place or "", tok.pos))
end

-- The source text from `firstPos` to the last thing read, exactly as it was written.
local function sourceFrom(state: ParserState, firstPos: number): string
	return string.sub(state.source, firstPos, state.readTo)
end

-- What a command draws as plain text, or nil if it can't.
local function commandText(name: string): string?
	local symbol = GREEK_AND_SYMBOLS[name]
	if symbol ~= nil then
		return symbol.text
	elseif UPRIGHT_FUNCS[name] ~= nil then
		return UPRIGHT_FUNCS[name].text
	end
	return ESCAPED_LITERALS[name] or SPACE_COMMANDS[name]
end

-- Reads a {...} group as plain text, or returns nil if there isn't one. `drawnBy` is the command that draws the text,
-- "text" or "operatorname". Only \text keeps the spaces between words. A group that isn't drawn isn't checked either.
local function readPlainGroup(state: ParserState, drawnBy: string?): string?
	local open = peek(state)
	if open.kind ~= "lbrace" then
		return nil
	end
	consume(state)

	local parts: { string } = {}
	local braceDepth = 1
	while braceDepth > 0 do
		local tok = peek(state)
		if tok.kind == "eof" then
			addError(state, string.format("Missing closing '}' for group at position %d", open.pos))
			break
		end
		if drawnBy == "text" and tok.pos > state.readTo + 1 then
			table.insert(parts, " ")
		end
		consume(state)
		if tok.kind == "lbrace" then
			braceDepth += 1
		elseif tok.kind == "rbrace" then
			braceDepth -= 1
		elseif tok.kind == "command" then
			local text = commandText(tok.value)
			if text == nil and drawnBy then
				while peek(state).kind == "lbrace" do
					readPlainGroup(state)
				end
				text = sourceFrom(state, tok.pos)
				addError(
					state,
					string.format(
						"Unsupported command '\\%s' inside \\%s at position %d",
						tok.value,
						drawnBy,
						tok.pos
					)
				)
			end
			table.insert(parts, text or "\\" .. tok.value)
		else
			if drawnBy and (tok.value == "$" or tok.kind == "rowsep") then
				addUnexpected(state, tok)
			end
			table.insert(parts, tok.value)
		end
	end
	return table.concat(parts)
end

local parseRow: (state: ParserState, stopOnRBrack: boolean) -> AstNode
local parseAtom: (state: ParserState) -> AstNode
local parseArg: (state: ParserState) -> AstNode

local function isRowStop(tok: Token, stopOnRBrack: boolean): boolean
	if tok.kind == "eof" or tok.kind == "rbrace" or tok.kind == "amp" or tok.kind == "rowsep" then
		return true
	end
	if stopOnRBrack and tok.kind == "rbrack" then
		return true
	end
	return tok.kind == "command" and (tok.value == "middle" or tok.value == "right" or tok.value == "end")
end

-- Reads the bracket after \left, \middle, \right or \big. What is no bracket is left alone: it belongs to the formula, or
-- closes a group around the missing bracket.
local function parseDelimiterToken(state: ParserState): string
	local tok = peek(state)
	local isCommand = tok.kind == "command"
	local symbol = if isCommand then COMMAND_DELIMITERS[tok.value] else TYPED_DELIMITERS[tok.value]
	if symbol ~= nil then
		consume(state)
		return symbol
	elseif isCommand and table.find(OTHER_DELIMITERS, tok.value) then
		consume(state)
		addError(state, string.format("Unsupported delimiter \\%s at position %d", tok.value, tok.pos))
		return ""
	end
	addError(state, string.format("Expected delimiter at position %d", tok.pos))
	return ""
end

-- Skips to the \end that closes this \begin and keeps everything between them as written.
local function parseUnsupportedEnvironment(state: ParserState, envName: string, startPos: number): AstNode
	local openCount = 1
	while openCount > 0 do
		local tok = peek(state)
		if tok.kind == "eof" then
			addError(state, string.format("Missing \\end{%s} for \\begin at position %d", envName, startPos))
			break
		end
		consume(state)
		if tok.kind == "command" and (tok.value == "begin" or tok.value == "end") then
			if readPlainGroup(state) == envName then
				openCount += if tok.value == "begin" then 1 else -1
			end
		end
	end
	return {
		kind = "Fallback",
		rawTex = sourceFrom(state, startPos),
		reason = "Unsupported environment: " .. envName,
	}
end

-- What ends a matrix: its \end, the end of the input, or the } of a group that is open around it. That } is left
-- alone, so the group still closes. With no group open, a } is a stray one inside the matrix.
local function endsMatrix(state: ParserState, tok: Token): boolean
	return (tok.kind == "command" and tok.value == "end")
		or tok.kind == "eof"
		or (tok.kind == "rbrace" and state.openGroups > 0)
end

local function parseMatrix(state: ParserState, envName: string, startPos: number): AstNode
	local delimSpec = MATRIX_DELIMS[envName]
	if delimSpec == nil then
		return parseUnsupportedEnvironment(state, envName, startPos)
	end

	local rows: { { AstNode } } = {}
	local currentRow: { AstNode } = {}

	while not endsMatrix(state, peek(state)) do
		table.insert(currentRow, parseRow(state, false))

		local sep = peek(state)
		if sep.kind == "amp" then
			consume(state)
		elseif sep.kind == "rowsep" then
			consume(state)
			table.insert(rows, currentRow)
			currentRow = {}
		elseif not endsMatrix(state, sep) then
			addUnexpected(state, sep, " in " .. envName)
			consume(state)
		end
	end

	local last = peek(state)
	if last.kind ~= "command" then
		addError(state, string.format("Missing \\end{%s} for \\begin at position %d", envName, startPos))
	else
		consume(state)
		local endName = readPlainGroup(state)
		if endName == nil then
			addError(state, string.format("Expected environment name after \\end at position %d", last.pos))
		elseif endName ~= envName then
			addError(
				state,
				string.format(
					"Mismatched environment \\end{%s} for \\begin{%s} at position %d",
					endName,
					envName,
					startPos
				)
			)
		end
	end

	if #currentRow > 0 then
		table.insert(rows, currentRow)
	end

	return {
		kind = "Matrix",
		rows = rows,
		delim = if delimSpec ~= "" then delimSpec else nil,
		align = if envName == "cases" then "left" else nil,
		rawTex = sourceFrom(state, startPos),
	}
end

local CLOSED_BY: { [string]: string } = { left = "right", begin = "end" }

-- Skips a group that is nested too deeply as a whole, so that what follows it is still read.
local function skipTooDeep(state: ParserState): AstNode
	local first = peek(state)
	addError(
		state,
		string.format("Maximum recursion depth (%d) exceeded at position %d", state.maxDepth, first.pos)
	)
	if readPlainGroup(state) == nil then
		consume(state)
		local closing = CLOSED_BY[first.value]
		local openCount = if closing then 1 else 0
		-- A } ends a group around this one, so the closing command is missing.
		while openCount > 0 and peek(state).kind ~= "rbrace" and peek(state).kind ~= "eof" do
			if readPlainGroup(state) == nil then
				local name = consume(state).value
				openCount += if name == first.value then 1 elseif name == closing then -1 else 0
			end
		end
		if closing == "end" then
			readPlainGroup(state)
		elseif closing == "right" and openCount == 0 then
			parseDelimiterToken(state)
		end
	end
	return {
		kind = "Fallback",
		rawTex = sourceFrom(state, first.pos),
		reason = "Max recursion depth exceeded",
	}
end

-- Reads what a command, ^ or _ applies to. The caller counts the level of nesting.
parseArg = function(state: ParserState): AstNode
	local tok = peek(state)
	if isRowStop(tok, false) then
		-- Left alone, because it closes a group around the missing argument.
		addError(state, string.format("Expected argument at position %d", tok.pos))
		return { kind = "Glyph", text = "", style = "normal" }
	end
	if state.depth > state.maxDepth then
		return skipTooDeep(state)
	end

	if tok.kind == "lbrace" then
		consume(state)
		state.openGroups += 1
		local inner = parseRow(state, false)
		state.openGroups -= 1
		if peek(state).kind == "rbrace" then
			consume(state)
		else
			addError(state, string.format("Missing closing '}' for group at position %d", tok.pos))
		end
		return inner
	end

	if tok.kind == "number" and #tok.value > 1 then
		-- As in LaTeX, an unbraced argument is one digit: \frac12 is 1/2, and x^10 is x^1 followed by 0.
		local digit = string.sub(tok.value, 1, 1)
		state.readTo = tok.pos
		tok.value = string.sub(tok.value, 2)
		tok.pos += 1
		return { kind = "Glyph", text = digit, style = "normal" }
	end

	return parseAtom(state)
end

local KEEPS_BRACES = { Bracket = true, Delim = true, BigOp = true, Style = true }

-- The braces of \text and \mathrm do what other braces do (see parseAtom): 12\text{:}30 has no gaps, and a script
-- after \mathrm{\sum_i} isn't one of its limits. A row around what is in them does that. A word needs none.
local function asOrdinary(node: AstNode): AstNode
	local isSign = node.kind == "Glyph" and utf8.len(node.text) == 1 and not string.find(node.text, "[%w ]")
	local isOperator = node.kind == "Glyph" and node.style == "op"
	if isSign or isOperator or KEEPS_BRACES[node.kind] then
		return { kind = "Row", children = { node } }
	end
	return node
end

local function isPrime(tok: Token): boolean
	return tok.kind == "symbol" and (tok.value == "'" or tok.value == "′")
end

parseAtom = function(state: ParserState): AstNode
	-- \left and \begin open a group that is one level deeper.
	local depth = state.depth + (if CLOSED_BY[peek(state).value] then 1 else 0)
	if depth > state.maxDepth then
		return skipTooDeep(state)
	end

	if peek(state).kind == "lbrace" then
		state.depth += 1
		local inner = parseArg(state)
		state.depth -= 1
		local isSymbol = inner.kind == "Glyph" and inner.style ~= "italic"
		if isSymbol or KEEPS_BRACES[inner.kind] then
			-- Braces turn off a symbol's spacing: 1{,}000 has no gap after the comma. They also end an operator, so
			-- {\sum_i}^2 is the square of a sum, and \displaystyle.
			return { kind = "Row", children = { inner } }
		end
		return inner
	end

	local tok = consume(state)
	-- \π is a command of that name, and not the letter.
	local sign = if tok.kind == "symbol" then tok.value else ""

	if isPrime(tok) then
		return { kind = "Glyph", text = "′", style = "normal" }
	elseif tok.kind == "number" then
		return { kind = "Glyph", text = tok.value, style = "normal" }
	elseif tok.kind == "ident" or GREEK_LETTERS[sign] then
		return { kind = "Glyph", text = tok.value, style = if state.upright then "normal" else "italic" }
	elseif TYPED_BRACKETS[sign] ~= nil then
		local bracket = TYPED_BRACKETS[sign]
		return { kind = "Bracket", symbol = bracket.symbol, size = 1, side = bracket.side }
	elseif TYPED_BIG_OPS[sign] then
		return { kind = "BigOp", symbol = sign, rawTex = sign }
	elseif tok.kind == "symbol" or tok.kind == "lbrack" or tok.kind == "rbrack" then
		if tok.value == "$" then
			addUnexpected(state, tok)
		end
		local display = if tok.value == "-" then "−" else tok.value
		return { kind = "Glyph", text = display, style = "normal" }
	elseif tok.kind == "command" then
		local name = tok.value

		if name == "frac" or name == "dfrac" or name == "tfrac" or name == "cfrac" then
			state.depth += 1
			local num = parseArg(state)
			local den = parseArg(state)
			state.depth -= 1
			return { kind = "Frac", num = num, den = den }
		elseif name == "binom" or name == "dbinom" or name == "tbinom" then
			state.depth += 1
			local top = parseArg(state)
			local bottom = parseArg(state)
			state.depth -= 1
			local body: FracNode = { kind = "Frac", num = top, den = bottom, bar = false }
			-- In a row of its own, because it's spaced like a letter and not like other brackets.
			return { kind = "Row", children = { { kind = "Delim", left = "(", right = ")", body = body } } }
		elseif name == "sqrt" then
			state.depth += 1
			local rootIndex: AstNode? = nil
			if peek(state).kind == "lbrack" then
				consume(state)
				rootIndex = parseRow(state, true)
				if peek(state).kind == "rbrack" then
					consume(state)
				else
					addError(
						state,
						string.format("Missing ']' in \\sqrt optional index at position %d", tok.pos)
					)
				end
			end
			local body = parseArg(state)
			state.depth -= 1
			return { kind = "Sqrt", index = rootIndex, body = body, rawTex = sourceFrom(state, tok.pos) }
		elseif name == "left" then
			state.depth += 1
			local leftDelim = parseDelimiterToken(state)
			local body = parseRow(state, false)
			local rest: { { symbol: string, body: AstNode } } = {}
			while peek(state).kind == "command" and peek(state).value == "middle" do
				consume(state)
				local symbol = parseDelimiterToken(state)
				table.insert(rest, { symbol = symbol, body = parseRow(state, false) })
			end
			local rightDelim = ""
			if peek(state).kind == "command" and peek(state).value == "right" then
				consume(state)
				rightDelim = parseDelimiterToken(state)
			else
				addError(state, string.format("Missing matching \\right for \\left at position %d", tok.pos))
			end
			state.depth -= 1
			return {
				kind = "Delim",
				left = leftDelim,
				right = rightDelim,
				body = body,
				rest = if #rest > 0 then rest else nil,
				rawTex = sourceFrom(state, tok.pos),
			}
		elseif BRACKETS[name] ~= nil then
			local bracket = BRACKETS[name]
			return { kind = "Bracket", symbol = bracket.symbol, size = 1, side = bracket.side }
		elseif SIZED_BRACKETS[name] ~= nil then
			local sized = SIZED_BRACKETS[name]
			local symbol = parseDelimiterToken(state)
			return { kind = "Bracket", symbol = symbol, size = sized.size, side = sized.side }
		elseif name == "begin" then
			local envName = readPlainGroup(state)
			if envName == nil then
				addError(
					state,
					string.format("Expected environment name after \\begin at position %d", tok.pos)
				)
				return { kind = "Fallback", rawTex = "\\begin", reason = "Missing environment name" }
			end
			state.depth += 1
			local node = parseMatrix(state, envName, tok.pos)
			state.depth -= 1
			return node
		elseif name == "mathrm" then
			local outerUpright = state.upright
			state.upright = true
			state.depth += 1
			local body = parseArg(state)
			state.depth -= 1
			state.upright = outerUpright
			return asOrdinary(body)
		elseif name == "text" or name == "operatorname" then
			local isStarred = name == "operatorname" and peek(state).value == "*"
			if isStarred then
				consume(state)
			end
			local plain = readPlainGroup(state, name)
			if plain ~= nil and name == "text" then
				return asOrdinary({ kind = "Glyph", text = plain, style = "normal" })
			elseif plain ~= nil then
				return {
					kind = "Glyph",
					text = plain,
					style = "op",
					limits = if isStarred then "auto" else nil,
				}
			end
			addError(state, string.format("Expected '{...}' after \\%s at position %d", name, tok.pos))
			return { kind = "Glyph", text = "", style = "normal" }
		elseif BIG_OPS[name] ~= nil then
			return {
				kind = "BigOp",
				symbol = BIG_OPS[name],
				lower = nil,
				upper = nil,
				rawTex = sourceFrom(state, tok.pos),
			}
		elseif UPRIGHT_FUNCS[name] ~= nil then
			local func = UPRIGHT_FUNCS[name]
			return { kind = "Glyph", text = func.text, style = "op", limits = func.limits }
		elseif name == "displaystyle" or name == "textstyle" then
			return { kind = "Style", style = if name == "displaystyle" then "display" else "text" }
		elseif name == "limits" or name == "nolimits" then
			-- parseScriptedAtom reads the ones that follow an operator.
			addError(state, string.format("\\%s without an operator at position %d", name, tok.pos))
			return { kind = "Row", children = {} }
		elseif GREEK_AND_SYMBOLS[name] ~= nil then
			local entry = GREEK_AND_SYMBOLS[name]
			return {
				kind = "Glyph",
				text = entry.text,
				style = if state.upright then "normal" else entry.style,
			}
		elseif SPACE_COMMANDS[name] ~= nil then
			return { kind = "Glyph", text = SPACE_COMMANDS[name], style = "normal" }
		elseif ESCAPED_LITERALS[name] ~= nil then
			return { kind = "Glyph", text = ESCAPED_LITERALS[name], style = "normal" }
		else
			-- Keep the brace arguments with the command, so a custom Fallback renderer gets all of \overset{a}{b}.
			while peek(state).kind == "lbrace" do
				readPlainGroup(state)
			end
			return {
				kind = "Fallback",
				rawTex = sourceFrom(state, tok.pos),
				reason = "Unsupported command: \\" .. name,
			}
		end
	end

	addUnexpected(state, tok)
	return { kind = "Glyph", text = "", style = "normal" }
end

-- What a token adds to a word inside \mathrm, or nil if it isn't part of one.
local function wordPart(tok: Token): string?
	if tok.kind == "ident" or tok.kind == "number" or (tok.kind == "symbol" and GREEK_LETTERS[tok.value]) then
		return tok.value
	end
	local symbol = if tok.kind == "command" then GREEK_AND_SYMBOLS[tok.value] else nil
	return if symbol ~= nil and symbol.style == "italic" then symbol.text else nil
end

-- Letters that follow each other in \mathrm are one word, drawn as one label: \mathrm{kg}.
local function readWord(state: ParserState): AstNode
	local parts: { string } = {}
	local part = wordPart(peek(state))
	while part ~= nil do
		table.insert(parts, part)
		consume(state)
		part = wordPart(peek(state))
	end
	return { kind = "Glyph", text = table.concat(parts), style = "normal" }
end

local function rowOf(children: { AstNode }): AstNode
	return if #children == 1 then children[1] else { kind = "Row", children = children }
end

local function parseScriptedAtom(state: ParserState): AstNode
	local first = peek(state)
	local base: AstNode
	if first.kind == "sup" or first.kind == "sub" then
		-- As in LaTeX, the script hangs on nothing. It's reported because something is probably missing.
		addUnexpected(state, first)
		base = { kind = "Row", children = {} }
	elseif isPrime(first) then
		base = { kind = "Row", children = {} }
	elseif state.upright and wordPart(first) ~= nil then
		base = readWord(state)
	else
		base = parseAtom(state)
	end
	-- Primes and what follows a ^ are one superscript, as in LaTeX: f'^2 is f^{\prime 2}.
	local sups: { AstNode } = {}
	local subs: { AstNode } = {}
	local hasSup = false
	local limits: Limits? = nil

	while true do
		local nextTok = peek(state)
		if nextTok.kind == "command" and (nextTok.value == "limits" or nextTok.value == "nolimits") then
			if base.kind ~= "BigOp" and not (base.kind == "Glyph" and base.style == "op") then
				break -- parseAtom reports it
			end
			consume(state)
			limits = (if nextTok.value == "limits" then "always" else "never") :: Limits
		elseif nextTok.kind == "sup" or isPrime(nextTok) then
			if hasSup then
				addError(state, string.format("Duplicate superscript at position %d", nextTok.pos))
			end
			if nextTok.kind == "sup" then
				consume(state)
				hasSup = true
			end
			state.depth += 1
			table.insert(sups, parseArg(state))
			state.depth -= 1
		elseif nextTok.kind == "sub" then
			if #subs > 0 then
				addError(state, string.format("Duplicate subscript at position %d", nextTok.pos))
			end
			consume(state)
			state.depth += 1
			table.insert(subs, parseArg(state))
			state.depth -= 1
		else
			break
		end
	end
	local supNode = if #sups > 0 then rowOf(sups) else nil
	local subNode = if #subs > 0 then rowOf(subs) else nil

	if base.kind == "BigOp" then
		base.upper, base.lower, base.limits = supNode, subNode, limits
		base.rawTex = sourceFrom(state, first.pos)
		return base
	elseif base.kind == "Glyph" and limits ~= nil then
		base.limits = limits
	end
	if supNode == nil and subNode == nil then
		return base
	end

	return {
		kind = "Script",
		base = base,
		sup = supNode,
		sub = subNode,
	}
end

-- Adds everything up to the end of the row to `children`.
local function readAtoms(state: ParserState, stopOnRBrack: boolean, children: { AstNode })
	while not isRowStop(peek(state), stopOnRBrack) do
		local before = state.index
		table.insert(children, parseScriptedAtom(state))
		if state.index == before then
			consume(state)
		end
	end
end

parseRow = function(state: ParserState, stopOnRBrack: boolean): AstNode
	local children: { AstNode } = {}
	readAtoms(state, stopOnRBrack, children)
	return rowOf(children)
end

local MathParser = {}

-- For the specs, which check something about every command.
MathParser.symbols = GREEK_AND_SYMBOLS

-- The default stands in for a limit that is left out, or that is NaN after a division by zero.
local function limitOr(limit: number?, default: number): number
	return if limit == nil or limit ~= limit then default else limit
end

function MathParser.parse(tex: string, options: ParseOptions?): ParseResult
	local given: ParseOptions = options or {}
	local errors: { string } = {}
	local tokens = tokenize(tex, limitOr(given.maxTokens, DEFAULT_MAX_TOKENS), errors)

	local state: ParserState = {
		source = tex,
		tokens = tokens,
		index = 1,
		readTo = 0,
		depth = 0,
		maxDepth = limitOr(given.maxDepth, DEFAULT_MAX_DEPTH),
		openGroups = 0,
		upright = false,
		errors = errors,
	}

	local children: { AstNode } = {}
	readAtoms(state, false, children)
	while peek(state).kind ~= "eof" do
		-- No group is open that this token could end, so it's skipped, and what follows it is still read.
		local stray = consume(state)
		addUnexpected(state, stray)
		if stray.value == "end" then
			readPlainGroup(state)
		end
		readAtoms(state, false, children)
	end

	return {
		ast = rowOf(children),
		errors = errors,
	}
end

return MathParser
