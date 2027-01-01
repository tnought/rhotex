--!strict
-- Dynamic formula container showing clean replacement (see FormulaSlot.luau),
-- formulas that always fit in the card, broken TeX from `view.errors`, and the commands that RhoTeX doesn't support,
-- which aren't errors: they are Fallback boxes in `view.box`.

local RhoTeX = require("../src")
local formulaSlot = require("./FormulaSlot")

-- The source of every part that RhoTeX doesn't support and draws as it was typed.
local function unsupportedParts(box: RhoTeX.Box, parts: { string }): { string }
	if box.kind == "Fallback" then
		table.insert(parts, box.payload.rawTex)
	end
	for _, child in ipairs(box.children or {}) do
		unsupportedParts(child, parts)
	end
	return parts
end

export type FormulaCard = {
	frame: Frame,
	setFormula: (tex: string) -> (),
	destroy: () -> (),
}

export type CardOptions = {
	fontSize: number?,
	color: Color3?,
}

local ReactiveFormulaCard = {}

function ReactiveFormulaCard.create(parent: Instance, initialTex: string?, options: CardOptions?): FormulaCard
	local fontSize = if options and options.fontSize then options.fontSize else 34
	local color = if options and options.color then options.color else Color3.fromRGB(240, 244, 250)

	local frame = Instance.new("Frame")
	frame.Name = "ReactiveFormulaCard"
	frame.BackgroundColor3 = Color3.fromRGB(28, 31, 40)
	frame.BorderSizePixel = 0
	frame.Size = UDim2.new(1, 0, 0, 176)
	frame.Parent = parent

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = frame

	local stage = Instance.new("Frame")
	stage.Name = "FormulaStage"
	stage.BackgroundTransparency = 1
	stage.Position = UDim2.fromOffset(16, 12)
	stage.Size = UDim2.new(1, -32, 0, 118)
	stage.ClipsDescendants = true
	stage.Parent = frame

	local errorLabel = Instance.new("TextLabel")
	errorLabel.Name = "Errors"
	errorLabel.BackgroundTransparency = 1
	errorLabel.FontFace = Font.fromEnum(Enum.Font.RobotoMono)
	errorLabel.TextSize = 13
	errorLabel.TextXAlignment = Enum.TextXAlignment.Left
	errorLabel.TextYAlignment = Enum.TextYAlignment.Top
	errorLabel.TextWrapped = true
	errorLabel.TextTruncate = Enum.TextTruncate.AtEnd
	errorLabel.Text = ""
	errorLabel.Position = UDim2.fromOffset(16, 134)
	errorLabel.Size = UDim2.new(1, -32, 0, 34)
	errorLabel.AutoLocalize = false
	errorLabel.Parent = frame

	local slot = formulaSlot(stage, { fontSize = fontSize, color = color })

	local function setFormula(tex: string)
		local view = slot.show(tex)
		if not view then
			return -- a newer formula has taken its place
		end

		local unsupported = unsupportedParts(view.box, {})
		if #view.errors > 0 then
			errorLabel.TextColor3 = Color3.fromRGB(255, 168, 120)
			errorLabel.Text = table.concat(view.errors, " | ")
		elseif #unsupported > 0 then
			errorLabel.TextColor3 = Color3.fromRGB(240, 208, 120)
			errorLabel.Text = "Not supported, shown as typed: " .. table.concat(unsupported, "  ")
		else
			errorLabel.TextColor3 = Color3.fromRGB(122, 210, 152)
			errorLabel.Text = `OK ({view.box.width}x{view.box.ascent + view.box.descent} px)`
		end
	end

	-- Drawing can wait for a font. The card doesn't, so what is typed meanwhile isn't missed.
	task.spawn(setFormula, initialTex or [[E = mc^2]])

	local function destroy()
		slot.clear()
		frame:Destroy()
	end

	return {
		frame = frame,
		setFormula = setFormula,
		destroy = destroy,
	}
end

-- Interactive panel for the Studio showcase: type any LaTeX or click a preset.
function ReactiveFormulaCard.mount(container: Instance): () -> ()
	local root = Instance.new("ScrollingFrame")
	root.Name = "ReactiveExample"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundColor3 = Color3.fromRGB(18, 20, 26)
	root.BorderSizePixel = 0
	root.AutomaticCanvasSize = Enum.AutomaticSize.Y
	root.CanvasSize = UDim2.new()
	root.ScrollBarThickness = 6
	root.Parent = container

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 18)
	padding.PaddingBottom = UDim.new(0, 18)
	padding.PaddingLeft = UDim.new(0, 18)
	padding.PaddingRight = UDim.new(0, 18)
	padding.Parent = root

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 12)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = root

	local input = Instance.new("TextBox")
	input.Name = "TexInput"
	input.LayoutOrder = 1
	input.Size = UDim2.new(1, 0, 0, 42)
	input.BackgroundColor3 = Color3.fromRGB(32, 36, 46)
	input.BorderSizePixel = 0
	input.ClearTextOnFocus = false
	input.ClipsDescendants = true -- keeps long source code inside; it scrolls with the cursor
	input.FontFace = Font.fromEnum(Enum.Font.RobotoMono)
	input.TextSize = 16
	input.TextColor3 = Color3.fromRGB(240, 244, 250)
	input.PlaceholderText = "Type LaTeX math (no $ delimiters)..."
	input.Text = [[F = G\frac{m_1 m_2}{r^2}]]
	input.TextXAlignment = Enum.TextXAlignment.Left
	input.Parent = root

	local inputCorner = Instance.new("UICorner")
	inputCorner.CornerRadius = UDim.new(0, 8)
	inputCorner.Parent = input

	local inputPad = Instance.new("UIPadding")
	inputPad.PaddingLeft = UDim.new(0, 12)
	inputPad.PaddingRight = UDim.new(0, 12)
	inputPad.Parent = input

	local presetsBar = Instance.new("Frame")
	presetsBar.Name = "Presets"
	presetsBar.LayoutOrder = 2
	presetsBar.BackgroundTransparency = 1
	presetsBar.Size = UDim2.fromScale(1, 0)
	presetsBar.AutomaticSize = Enum.AutomaticSize.Y
	presetsBar.Parent = root

	local presetsLayout = Instance.new("UIListLayout")
	presetsLayout.FillDirection = Enum.FillDirection.Horizontal
	presetsLayout.Wraps = true
	presetsLayout.Padding = UDim.new(0, 8)
	presetsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	presetsLayout.Parent = presetsBar

	local card = ReactiveFormulaCard.create(root, input.Text, { fontSize = 36 })
	card.frame.LayoutOrder = 3

	local connections: { RBXScriptConnection } = {}
	table.insert(
		connections,
		input:GetPropertyChangedSignal("Text"):Connect(function()
			card.setFormula(input.Text)
		end)
	)

	local presets = {
		{ label = "Valid fraction", tex = [[f'(x) = \lim_{h \to 0}\frac{f(x + h) - f(x)}{h}]] },
		{ label = "Missing brace error", tex = [[\frac{a + b]] },
		{ label = "Unbased script", tex = [[^{14}\mathrm{C}]] },
		{ label = "Unknown command", tex = [[c = \hypot{a}{b}]] },
		{
			label = "Tall matrix",
			tex = [[\begin{bmatrix} 1 & 0 & x \\ 0 & 1 & y \\ 0 & 0 & 1 \end{bmatrix}]],
		},
	}

	for index, preset in ipairs(presets) do
		local button = Instance.new("TextButton")
		button.LayoutOrder = index
		button.AutomaticSize = Enum.AutomaticSize.X
		button.Size = UDim2.fromOffset(0, 30)
		button.BackgroundColor3 = Color3.fromRGB(45, 51, 66)
		button.BorderSizePixel = 0
		button.FontFace = Font.fromEnum(Enum.Font.SourceSansSemibold)
		button.TextSize = 14
		button.TextColor3 = Color3.fromRGB(230, 236, 246)
		button.Text = preset.label
		button.AutoLocalize = false
		button.Parent = presetsBar

		local btnCorner = Instance.new("UICorner")
		btnCorner.CornerRadius = UDim.new(0, 6)
		btnCorner.Parent = button

		local btnPad = Instance.new("UIPadding")
		btnPad.PaddingLeft = UDim.new(0, 10)
		btnPad.PaddingRight = UDim.new(0, 10)
		btnPad.Parent = button

		table.insert(
			connections,
			button.Activated:Connect(function()
				input.Text = preset.tex
			end)
		)
	end

	return function()
		for _, conn in ipairs(connections) do
			conn:Disconnect()
		end
		card.destroy()
		root:Destroy()
	end
end

return ReactiveFormulaCard
