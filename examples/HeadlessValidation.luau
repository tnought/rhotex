--!strict
-- RhoTeX.layout reads and measures a formula without creating any UI instances:
-- - Find broken LaTeX and commands that aren't supported (Fallback boxes) before drawing.
-- - Estimate the size of a formula with a fixed-width measurer, which never waits for a font.

local RhoTeX = require("../src")

export type ValidationOptions = {
	allowFallbacks: boolean?,
	maxDepth: number?,
	maxTokens: number?,
}

export type ValidationReport = {
	ok: boolean,
	errors: { string },
	fallbacks: { string },
}

export type BoxEstimate = {
	width: number,
	height: number,
	ascent: number,
	descent: number,
}

local HeadlessValidation = {}

-- Lays a formula out without touching TextService: every character counts as 0.55 of the text size wide. A
-- measurer that the game registered for a Fallback handler of its own is left out, so the result never depends
-- on it.
local function layoutOffline(tex: string, fontSize: number, limits: ValidationOptions?): RhoTeX.Layout
	return RhoTeX.layout(tex, {
		fontSize = fontSize,
		maxDepth = if limits then limits.maxDepth else nil,
		maxTokens = if limits then limits.maxTokens else nil,
		measureText = function(text, _font, size)
			local count = utf8.len(text) or #text
			return {
				width = math.ceil(count * size * 0.55),
				height = size,
			}
		end,
		measureFallback = function()
			return nil
		end,
	})
end

-- Lists the source of every part that would be drawn as raw code.
local function collectFallbacks(box: RhoTeX.Box, fallbacks: { string })
	if box.kind == "Fallback" then
		table.insert(fallbacks, box.payload.rawTex)
	end
	for _, child in ipairs(box.children or {}) do
		collectFallbacks(child, fallbacks)
	end
end

-- Reads `tex` without drawing it, and lists its errors and the parts that would be drawn as raw code.
function HeadlessValidation.validateFormula(tex: string, options: ValidationOptions?): ValidationReport
	local allowFallbacks = if options and options.allowFallbacks ~= nil then options.allowFallbacks else false

	local result = layoutOffline(tex, 24, options)
	local fallbacks: { string } = {}
	collectFallbacks(result.box, fallbacks)

	return {
		ok = #result.errors == 0 and (allowFallbacks or #fallbacks == 0),
		errors = result.errors,
		fallbacks = fallbacks,
	}
end

-- Estimates layout bounds offline without touching TextService.
function HeadlessValidation.estimateSize(tex: string, fontSize: number?): BoxEstimate
	local box = layoutOffline(tex, fontSize or 24).box
	return {
		width = box.width,
		height = box.ascent + box.descent,
		ascent = box.ascent,
		descent = box.descent,
	}
end

function HeadlessValidation.mount(container: Instance): () -> ()
	local root = Instance.new("ScrollingFrame")
	root.Name = "HeadlessValidationExample"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundColor3 = Color3.fromRGB(20, 23, 30)
	root.BorderSizePixel = 0
	root.AutomaticCanvasSize = Enum.AutomaticSize.Y
	root.CanvasSize = UDim2.new()
	root.ScrollBarThickness = 6
	root.Parent = container

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 20)
	padding.PaddingBottom = UDim.new(0, 20)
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
		[[c = \hypot{a}{b}]],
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

		local status = if report.ok then "PASS" else "REJECT"
		local details = {}
		if #report.errors > 0 then
			table.insert(details, `errors: {table.concat(report.errors, "; ")}`)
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
