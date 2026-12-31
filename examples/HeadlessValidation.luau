--!strict
-- Pure headless usage of MathParser and MathLayout without creating any UI instances:
-- - Validate LaTeX syntax, unknown commands (Fallback), and Phase 2 nodes before rendering.
-- - Estimate pixel box dimensions offline with a deterministic fixed-width measurer.

local MathLayout = require("../src/MathLayout")
local MathParser = require("../src/MathParser")

export type ValidationOptions = {
	allowPhase2: boolean?,
	allowFallbacks: boolean?,
	maxDepth: number?,
	maxTokens: number?,
}

export type ValidationReport = {
	ok: boolean,
	errors: { string },
	phase2Nodes: { string },
	fallbacks: { string },
}

export type BoxEstimate = {
	width: number,
	height: number,
	ascent: number,
	descent: number,
}

local HeadlessValidation = {}

local function walkAst(node: MathParser.AstNode, phase2Nodes: { string }, fallbacks: { string })
	if node.kind == "Row" then
		for _, child in ipairs(node.children) do
			walkAst(child, phase2Nodes, fallbacks)
		end
	elseif node.kind == "Frac" then
		walkAst(node.num, phase2Nodes, fallbacks)
		walkAst(node.den, phase2Nodes, fallbacks)
	elseif node.kind == "Script" then
		walkAst(node.base, phase2Nodes, fallbacks)
		if node.sup then
			walkAst(node.sup, phase2Nodes, fallbacks)
		end
		if node.sub then
			walkAst(node.sub, phase2Nodes, fallbacks)
		end
	elseif node.kind == "Sqrt" then
		table.insert(phase2Nodes, node.rawTex or "[Sqrt]")
		if node.index then
			walkAst(node.index, phase2Nodes, fallbacks)
		end
		walkAst(node.body, phase2Nodes, fallbacks)
	elseif node.kind == "Delim" then
		table.insert(phase2Nodes, node.rawTex or "[Delim]")
		walkAst(node.body, phase2Nodes, fallbacks)
	elseif node.kind == "BigOp" then
		table.insert(phase2Nodes, node.rawTex or "[BigOp]")
		if node.lower then
			walkAst(node.lower, phase2Nodes, fallbacks)
		end
		if node.upper then
			walkAst(node.upper, phase2Nodes, fallbacks)
		end
	elseif node.kind == "Matrix" then
		table.insert(phase2Nodes, node.rawTex or "[Matrix]")
		for _, row in ipairs(node.rows) do
			for _, cell in ipairs(row) do
				walkAst(cell, phase2Nodes, fallbacks)
			end
		end
	elseif node.kind == "Fallback" then
		table.insert(fallbacks, node.rawTex)
	end
end

-- Parses `tex` with pure Luau (zero Roblox UI calls) and inspects errors, Phase 2 nodes, and fallbacks.
function HeadlessValidation.validateFormula(tex: string, options: ValidationOptions?): ValidationReport
	local allowPhase2 = if options and options.allowPhase2 ~= nil then options.allowPhase2 else false
	local allowFallbacks = if options and options.allowFallbacks ~= nil then options.allowFallbacks else false

	local parsed = MathParser.parse(tex, {
		maxDepth = if options then options.maxDepth else nil,
		maxTokens = if options then options.maxTokens else nil,
	})

	local phase2Nodes: { string } = {}
	local fallbacks: { string } = {}
	walkAst(parsed.ast, phase2Nodes, fallbacks)

	local ok = #parsed.errors == 0
		and (allowPhase2 or #phase2Nodes == 0)
		and (allowFallbacks or #fallbacks == 0)

	return {
		ok = ok,
		errors = parsed.errors,
		phase2Nodes = phase2Nodes,
		fallbacks = fallbacks,
	}
end

-- Estimates layout bounds offline without touching TextService.
function HeadlessValidation.estimateSize(tex: string, fontSize: number?): BoxEstimate
	local parsed = MathParser.parse(tex)
	local box = MathLayout.layout(parsed.ast, {
		fontSize = fontSize or 24,
		measureText = function(text, _font, size)
			local count = utf8.len(text) or #text
			return {
				width = math.ceil(count * size * 0.55),
				height = size,
			}
		end,
	})
	return {
		width = box.width,
		height = box.ascent + box.descent,
		ascent = box.ascent,
		descent = box.descent,
	}
end

function HeadlessValidation.mount(container: Instance): () -> ()
	local root = Instance.new("Frame")
	root.Name = "HeadlessValidationExample"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundColor3 = Color3.fromRGB(20, 23, 30)
	root.BorderSizePixel = 0
	root.Parent = container

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 20)
	padding.PaddingLeft = UDim.new(0, 20)
	padding.PaddingRight = UDim.new(0, 20)
	padding.Parent = root

	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 12)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = root

	local samples = {
		[[F = G\frac{m_1 m_2}{r^2}]],
		[[\frac{a + b]],
		[[\binom{n}{k}]],
		[[c = \sqrt{a^2 + b^2}]],
	}

	for index, tex in ipairs(samples) do
		local report = HeadlessValidation.validateFormula(tex)
		local size = HeadlessValidation.estimateSize(tex, 28)

		local card = Instance.new("Frame")
		card.LayoutOrder = index
		card.Size = UDim2.new(1, 0, 0, 88)
		card.BackgroundColor3 = Color3.fromRGB(30, 34, 44)
		card.BorderSizePixel = 0
		card.Parent = root

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 8)
		corner.Parent = card

		local status = if report.ok then "PASS (Phase 1 ready)" else "REJECT"
		local details = {}
		if #report.errors > 0 then
			table.insert(details, `errors: {table.concat(report.errors, "; ")}`)
		end
		if #report.phase2Nodes > 0 then
			table.insert(details, `phase2: {table.concat(report.phase2Nodes, ", ")}`)
		end
		if #report.fallbacks > 0 then
			table.insert(details, `fallbacks: {table.concat(report.fallbacks, ", ")}`)
		end
		if #details == 0 then
			table.insert(details, `est. box: {size.width}x{size.height} px (ascent {size.ascent})`)
		end

		local textLabel = Instance.new("TextLabel")
		textLabel.BackgroundTransparency = 1
		textLabel.Position = UDim2.fromOffset(14, 10)
		textLabel.Size = UDim2.new(1, -28, 1, -20)
		textLabel.FontFace = Font.fromEnum(Enum.Font.RobotoMono)
		textLabel.TextSize = 14
		textLabel.TextXAlignment = Enum.TextXAlignment.Left
		textLabel.TextYAlignment = Enum.TextYAlignment.Top
		textLabel.TextWrapped = true
		textLabel.TextColor3 = if report.ok
			then Color3.fromRGB(140, 220, 168)
			else Color3.fromRGB(255, 178, 132)
		textLabel.Text = `{tex}\n[{status}] {table.concat(details, " | ")}`
		textLabel.AutoLocalize = false
		textLabel.Parent = card
	end

	return function()
		root:Destroy()
	end
end

return HeadlessValidation
