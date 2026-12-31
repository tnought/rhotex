--!strict
-- ReplicatedStorage/RhoTeX/MathParser.luau
-- Layer 1: Pure-Luau LaTeX math-subset tokenizer and recursive-descent parser.

export type GlyphStyle = "normal" | "italic" | "op"

export type RowNode = { kind: "Row", children: { AstNode } }
export type GlyphNode = { kind: "Glyph", text: string, style: GlyphStyle }
export type FracNode = { kind: "Frac", num: AstNode, den: AstNode }
export type SqrtNode = { kind: "Sqrt", index: AstNode?, body: AstNode }
export type ScriptNode = { kind: "Script", base: AstNode, sup: AstNode?, sub: AstNode? }
export type DelimNode = { kind: "Delim", left: string, right: string, body: AstNode }
export type BigOpNode = { kind: "BigOp", symbol: string, lower: AstNode?, upper: AstNode? }
export type MatrixNode = { kind: "Matrix", rows: { { AstNode } }, delim: string? }
export type FallbackNode = { kind: "Fallback", rawTex: string, reason: string }

export type AstNode =
	| RowNode
	| GlyphNode
	| FracNode
	| SqrtNode
	| ScriptNode
	| DelimNode
	| BigOpNode
	| MatrixNode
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
	pos: number,
}

type ParserState = {
	tokens: { Token },
	index: number,
	depth: number,
	maxDepth: number,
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
	le = { text = "≤", style = "normal" },
	leq = { text = "≤", style = "normal" },
	ge = { text = "≥", style = "normal" },
	geq = { text = "≥", style = "normal" },
	ne = { text = "≠", style = "normal" },
	neq = { text = "≠", style = "normal" },
	approx = { text = "≈", style = "normal" },
	equiv = { text = "≡", style = "normal" },
	sim = { text = "∼", style = "normal" },
	to = { text = "→", style = "normal" },
	rightarrow = { text = "→", style = "normal" },
	leftarrow = { text = "←", style = "normal" },
	Rightarrow = { text = "⇒", style = "normal" },
	Leftarrow = { text = "⇐", style = "normal" },
	Leftrightarrow = { text = "⇔", style = "normal" },
	infty = { text = "∞", style = "normal" },
	partial = { text = "∂", style = "normal" },
	nabla = { text = "∇", style = "normal" },
	forall = { text = "∀", style = "normal" },
	exists = { text = "∃", style = "normal" },
	["in"] = { text = "∈", style = "normal" },
	notin = { text = "∉", style = "normal" },
	subset = { text = "⊂", style = "normal" },
	subseteq = { text = "⊆", style = "normal" },
	cup = { text = "∪", style = "normal" },
	cap = { text = "∩", style = "normal" },
	emptyset = { text = "∅", style = "normal" },
	dots = { text = "…", style = "normal" },
	ldots = { text = "…", style = "normal" },
	cdots = { text = "⋯", style = "normal" },
	degree = { text = "°", style = "normal" },
}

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

local UPRIGHT_FUNCS: { [string]: boolean } = {
	sin = true,
	cos = true,
	tan = true,
	cot = true,
	sec = true,
	csc = true,
	arcsin = true,
	arccos = true,
	arctan = true,
	sinh = true,
	cosh = true,
	tanh = true,
	log = true,
	ln = true,
	exp = true,
	lim = true,
	det = true,
	max = true,
	min = true,
	gcd = true,
	mod = true,
}

local MATRIX_DELIMS: { [string]: string } = {
	matrix = "",
	pmatrix = "()",
	bmatrix = "[]",
	Bmatrix = "{}",
	vmatrix = "||",
	Vmatrix = "‖‖",
}

local SPACE_COMMANDS: { [string]: string } = {
	[" "] = " ",
	[","] = " ",
	[";"] = " ",
	[":"] = " ",
	quad = "  ",
	qquad = "    ",
}

local ESCAPED_LITERALS: { [string]: string } = {
	["{"] = "{",
	["}"] = "}",
	["%"] = "%",
	["_"] = "_",
	["&"] = "&",
	["#"] = "#",
	["$"] = "$",
	["|"] = "‖",
}

local function tokenize(src: string, maxTokens: number, errors: { string }): { Token }
	local tokens: { Token } = {}
	local len = #src
	local i = 1

	local function push(kind: TokenKind, value: string, pos: number)
		table.insert(tokens, { kind = kind, value = value, pos = pos })
	end

	while i <= len do
		if #tokens >= maxTokens then
			table.insert(errors, string.format("Token limit (%d) exceeded at position %d", maxTokens, i))
			break
		end

		local ch = string.sub(src, i, i)

		if ch == " " or ch == "\t" or ch == "\n" or ch == "\r" then
			i += 1
		elseif ch == "\\" then
			local startPos = i
			local nextCh = string.sub(src, i + 1, i + 1)
			if nextCh == "" then
				table.insert(errors, string.format("Trailing backslash at position %d", startPos))
				i += 1
			elseif nextCh == "\\" then
				push("rowsep", "\\\\", startPos)
				i += 2
			elseif string.match(nextCh, "^[A-Za-z]$") ~= nil then
				local name = string.match(src, "^([A-Za-z]+)", i + 1) :: string
				push("command", name, startPos)
				i += 1 + #name
			else
				push("command", nextCh, startPos)
				i += 2
			end
		elseif ch == "{" then
			push("lbrace", ch, i)
			i += 1
		elseif ch == "}" then
			push("rbrace", ch, i)
			i += 1
		elseif ch == "[" then
			push("lbrack", ch, i)
			i += 1
		elseif ch == "]" then
			push("rbrack", ch, i)
			i += 1
		elseif ch == "^" then
			push("sup", ch, i)
			i += 1
		elseif ch == "_" then
			push("sub", ch, i)
			i += 1
		elseif ch == "&" then
			push("amp", ch, i)
			i += 1
		elseif string.match(ch, "^[0-9]$") ~= nil then
			local num = string.match(src, "^([0-9]+%.?[0-9]*)", i) :: string
			push("number", num, i)
			i += #num
		elseif string.match(ch, "^[A-Za-z]$") ~= nil then
			push("ident", ch, i)
			i += 1
		else
			local utf8Char = string.match(src, "^" .. utf8.charpattern, i)
			if utf8Char ~= nil then
				push("symbol", utf8Char, i)
				i += #utf8Char
			else
				push("symbol", ch, i)
				i += 1
			end
		end
	end

	push("eof", "", len + 1)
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
	end
	return tok
end

local function addError(state: ParserState, msg: string)
	table.insert(state.errors, msg)
end

local function readPlainGroupText(state: ParserState): string?
	if peek(state).kind ~= "lbrace" then
		return nil
	end
	consume(state)
	local parts: { string } = {}
	local braceDepth = 1
	while peek(state).kind ~= "eof" and braceDepth > 0 do
		local tok = consume(state)
		if tok.kind == "lbrace" then
			braceDepth += 1
			table.insert(parts, "{")
		elseif tok.kind == "rbrace" then
			braceDepth -= 1
			if braceDepth > 0 then
				table.insert(parts, "}")
			end
		elseif tok.kind == "command" then
			table.insert(parts, "\\" .. tok.value)
		else
			table.insert(parts, tok.value)
		end
	end
	return table.concat(parts)
end

local function parseDelimiterToken(state: ParserState): string
	local tok = consume(state)
	if tok.kind == "symbol" then
		if tok.value == "." then
			return ""
		end
		return tok.value
	elseif tok.kind == "lbrack" or tok.kind == "rbrack" then
		return tok.value
	elseif tok.kind == "command" then
		local lit = ESCAPED_LITERALS[tok.value]
		if lit ~= nil then
			return lit
		end
		if tok.value == "langle" then
			return "⟨"
		elseif tok.value == "rangle" then
			return "⟩"
		elseif tok.value == "lfloor" then
			return "⌊"
		elseif tok.value == "rfloor" then
			return "⌋"
		elseif tok.value == "lceil" then
			return "⌈"
		elseif tok.value == "rceil" then
			return "⌉"
		end
		addError(state, string.format("Unsupported delimiter \\%s at position %d", tok.value, tok.pos))
		return ""
	end
	addError(state, string.format("Expected delimiter at position %d", tok.pos))
	return ""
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
	if tok.kind == "command" and (tok.value == "right" or tok.value == "end") then
		return true
	end
	return false
end

local function parseMatrix(state: ParserState, envName: string, startPos: number): AstNode
	local delimSpec = MATRIX_DELIMS[envName]
	if delimSpec == nil then
		local rawParts = { "\\begin{" .. envName .. "}" }
		while peek(state).kind ~= "eof" do
			local tok = peek(state)
			if tok.kind == "command" and tok.value == "end" then
				consume(state)
				local endName = readPlainGroupText(state) or ""
				table.insert(rawParts, "\\end{" .. endName .. "}")
				if endName == envName then
					break
				end
			else
				consume(state)
				table.insert(rawParts, if tok.kind == "command" then "\\" .. tok.value else tok.value)
			end
		end
		return {
			kind = "Fallback",
			rawTex = table.concat(rawParts),
			reason = "Unsupported environment: " .. envName,
		}
	end

	local rows: { { AstNode } } = {}
	local currentRow: { AstNode } = {}

	while peek(state).kind ~= "eof" do
		local tok = peek(state)
		if tok.kind == "command" and tok.value == "end" then
			consume(state)
			local endName = readPlainGroupText(state)
			if endName ~= envName then
				addError(
					state,
					string.format(
						"Mismatched environment \\end{%s} for \\begin{%s} at position %d",
						tostring(endName),
						envName,
						startPos
					)
				)
			end
			break
		end

		local cell = parseRow(state, false)
		table.insert(currentRow, cell)

		local sep = peek(state)
		if sep.kind == "amp" then
			consume(state)
		elseif sep.kind == "rowsep" then
			consume(state)
			table.insert(rows, currentRow)
			currentRow = {}
		elseif sep.kind == "command" and sep.value == "end" then
			-- Handled on next iteration.
		else
			addError(state, string.format("Unexpected token '%s' in %s at position %d", sep.value, envName, sep.pos))
			consume(state)
		end
	end

	if #currentRow > 0 then
		table.insert(rows, currentRow)
	end

	return {
		kind = "Matrix",
		rows = rows,
		delim = if delimSpec ~= "" then delimSpec else nil,
	}
end

parseArg = function(state: ParserState): AstNode
	if state.depth >= state.maxDepth then
		addError(state, "Maximum recursion depth exceeded")
		return { kind = "Fallback", rawTex = "", reason = "Max recursion depth exceeded" }
	end

	local tok = peek(state)
	if tok.kind == "eof" then
		addError(state, string.format("Expected argument at position %d", tok.pos))
		return { kind = "Glyph", text = "", style = "normal" }
	end

	if tok.kind == "lbrace" then
		consume(state)
		state.depth += 1
		local inner = parseRow(state, false)
		state.depth -= 1
		if peek(state).kind == "rbrace" then
			consume(state)
		else
			addError(state, string.format("Missing closing '}' for group at position %d", tok.pos))
		end
		return inner
	end

	return parseAtom(state)
end

parseAtom = function(state: ParserState): AstNode
	if state.depth >= state.maxDepth then
		addError(state, "Maximum recursion depth exceeded")
		local tok = consume(state)
		return { kind = "Fallback", rawTex = tok.value, reason = "Max recursion depth exceeded" }
	end

	local tok = consume(state)

	if tok.kind == "number" then
		return { kind = "Glyph", text = tok.value, style = "normal" }
	elseif tok.kind == "ident" then
		return { kind = "Glyph", text = tok.value, style = "italic" }
	elseif tok.kind == "symbol" or tok.kind == "lbrack" or tok.kind == "rbrack" then
		local display = if tok.value == "-" then "−" else tok.value
		return { kind = "Glyph", text = display, style = "normal" }
	elseif tok.kind == "lbrace" then
		state.depth += 1
		local inner = parseRow(state, false)
		state.depth -= 1
		if peek(state).kind == "rbrace" then
			consume(state)
		else
			addError(state, string.format("Missing closing '}' for group at position %d", tok.pos))
		end
		return inner
	elseif tok.kind == "command" then
		local name = tok.value

		if name == "frac" or name == "dfrac" or name == "tfrac" then
			state.depth += 1
			local num = parseArg(state)
			local den = parseArg(state)
			state.depth -= 1
			return { kind = "Frac", num = num, den = den }
		elseif name == "sqrt" then
			state.depth += 1
			local rootIndex: AstNode? = nil
			if peek(state).kind == "lbrack" then
				consume(state)
				rootIndex = parseRow(state, true)
				if peek(state).kind == "rbrack" then
					consume(state)
				else
					addError(state, string.format("Missing ']' in \\sqrt optional index at position %d", tok.pos))
				end
			end
			local body = parseArg(state)
			state.depth -= 1
			return { kind = "Sqrt", index = rootIndex, body = body }
		elseif name == "left" then
			state.depth += 1
			local leftDelim = parseDelimiterToken(state)
			local body = parseRow(state, false)
			local rightDelim = ""
			if peek(state).kind == "command" and peek(state).value == "right" then
				consume(state)
				rightDelim = parseDelimiterToken(state)
			else
				addError(state, string.format("Missing matching \\right for \\left at position %d", tok.pos))
			end
			state.depth -= 1
			return { kind = "Delim", left = leftDelim, right = rightDelim, body = body }
		elseif name == "begin" then
			local envName = readPlainGroupText(state)
			if envName == nil then
				addError(state, string.format("Expected environment name after \\begin at position %d", tok.pos))
				return { kind = "Fallback", rawTex = "\\begin", reason = "Missing environment name" }
			end
			state.depth += 1
			local node = parseMatrix(state, envName, tok.pos)
			state.depth -= 1
			return node
		elseif name == "text" or name == "mathrm" or name == "operatorname" then
			local plain = readPlainGroupText(state)
			if plain ~= nil then
				return { kind = "Glyph", text = plain, style = if name == "operatorname" then "op" else "normal" }
			end
			addError(state, string.format("Expected '{...}' after \\%s at position %d", name, tok.pos))
			return { kind = "Glyph", text = "", style = "normal" }
		elseif BIG_OPS[name] ~= nil then
			return { kind = "BigOp", symbol = BIG_OPS[name], lower = nil, upper = nil }
		elseif UPRIGHT_FUNCS[name] then
			return { kind = "Glyph", text = name, style = "op" }
		elseif GREEK_AND_SYMBOLS[name] ~= nil then
			local entry = GREEK_AND_SYMBOLS[name]
			return { kind = "Glyph", text = entry.text, style = entry.style }
		elseif SPACE_COMMANDS[name] ~= nil then
			return { kind = "Glyph", text = SPACE_COMMANDS[name], style = "normal" }
		elseif ESCAPED_LITERALS[name] ~= nil then
			return { kind = "Glyph", text = ESCAPED_LITERALS[name], style = "normal" }
		else
			return {
				kind = "Fallback",
				rawTex = "\\" .. name,
				reason = "Unsupported command: \\" .. name,
			}
		end
	end

	addError(state, string.format("Unexpected token '%s' at position %d", tok.value, tok.pos))
	return { kind = "Glyph", text = "", style = "normal" }
end

local function parseScriptedAtom(state: ParserState): AstNode
	local base = parseAtom(state)
	local supNode: AstNode? = nil
	local subNode: AstNode? = nil

	while true do
		local nextTok = peek(state)
		if nextTok.kind == "sup" then
			consume(state)
			state.depth += 1
			local arg = parseArg(state)
			state.depth -= 1
			if supNode ~= nil then
				addError(state, string.format("Duplicate superscript at position %d", nextTok.pos))
			end
			supNode = arg
		elseif nextTok.kind == "sub" then
			consume(state)
			state.depth += 1
			local arg = parseArg(state)
			state.depth -= 1
			if subNode ~= nil then
				addError(state, string.format("Duplicate subscript at position %d", nextTok.pos))
			end
			subNode = arg
		else
			break
		end
	end

	if supNode == nil and subNode == nil then
		return base
	end

	if base.kind == "BigOp" then
		base.upper = supNode
		base.lower = subNode
		return base
	end

	return {
		kind = "Script",
		base = base,
		sup = supNode,
		sub = subNode,
	}
end

parseRow = function(state: ParserState, stopOnRBrack: boolean): AstNode
	local children: { AstNode } = {}

	while not isRowStop(peek(state), stopOnRBrack) do
		local before = state.index
		local node = parseScriptedAtom(state)
		table.insert(children, node)
		if state.index == before then
			consume(state)
		end
	end

	if #children == 1 then
		return children[1]
	end

	return { kind = "Row", children = children }
end

local MathParser = {}

function MathParser.parse(tex: string, options: ParseOptions?): ParseResult
	local maxDepth = if options and options.maxDepth then options.maxDepth else DEFAULT_MAX_DEPTH
	local maxTokens = if options and options.maxTokens then options.maxTokens else DEFAULT_MAX_TOKENS

	local errors: { string } = {}
	local tokens = tokenize(tex, maxTokens, errors)

	local state: ParserState = {
		tokens = tokens,
		index = 1,
		depth = 0,
		maxDepth = maxDepth,
		errors = errors,
	}

	local ast = parseRow(state, false)

	local trailing = peek(state)
	if trailing.kind ~= "eof" then
		addError(state, string.format("Unexpected trailing token '%s' at position %d", trailing.value, trailing.pos))
	end

	return {
		ast = ast,
		errors = errors,
	}
end

return MathParser
