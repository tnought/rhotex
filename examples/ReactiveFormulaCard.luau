--!strict
-- Dynamic formula container showing clean replacement via `view:unmount()`,
-- responsive fit with `UIScale`, and non-fatal parser diagnostics from `view.errors`.

local RhoTeX = require("../src")

export type FormulaCard = {
	frame: Frame,
	setFormula: (tex: string) -> RhoTeX.View,
	destroy: () -> (),
}

export type CardOptions = {
	fontSize: number?,
	maxWidth: number?,
	color: Color3?,
}

local ReactiveFormulaCard = {}

function ReactiveFormulaCard.create(parent: Instance, initialTex: string?, options: CardOptions?): FormulaCard
	local fontSize = if options and options.fontSize then options.fontSize else 34
	local maxWidth = if options and options.maxWidth then options.maxWidth else 480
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
	errorLabel.Position = UDim2.fromOffset(16, 134)
	errorLabel.Size = UDim2.new(1, -32, 0, 34)
	errorLabel.AutoLocalize = false
	errorLabel.Parent = frame

	local currentView: RhoTeX.View? = nil

	local function setFormula(tex: string): RhoTeX.View
		if currentView then
			currentView:unmount()
			currentView = nil
		end

		local view = RhoTeX.render(stage, tex, {
			fontSize = fontSize,
			color = color,
		})
		view.root.AnchorPoint = Vector2.new(0.5, 0.5)
		view.root.Position = UDim2.fromScale(0.5, 0.5)

		-- Keep wide formulas inside the card using UIScale instead of re-laying out at smaller sizes.
		if view.box.width > maxWidth and view.box.width > 0 then
			local scale = Instance.new("UIScale")
			scale.Scale = maxWidth / view.box.width
			scale.Parent = view.root
		end

		if #view.errors == 0 then
			errorLabel.TextColor3 = Color3.fromRGB(122, 210, 152)
			errorLabel.Text = `OK ({view.box.width}x{view.box.ascent + view.box.descent} px, 0 errors)`
		else
			errorLabel.TextColor3 = Color3.fromRGB(255, 168, 120)
			errorLabel.Text = table.concat(view.errors, " | ")
		end

		currentView = view
		return view
	end

	setFormula(initialTex or [[E = mc^2]])

	local function destroy()
		if currentView then
			currentView:unmount()
			currentView = nil
		end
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
	local root = Instance.new("Frame")
	root.Name = "ReactiveExample"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundColor3 = Color3.fromRGB(18, 20, 26)
	root.BorderSizePixel = 0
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
	presetsBar.Size = UDim2.new(1, 0, 0, 32)
	presetsBar.Parent = root

	local presetsLayout = Instance.new("UIListLayout")
	presetsLayout.FillDirection = Enum.FillDirection.Horizontal
	presetsLayout.Padding = UDim.new(0, 8)
	presetsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	presetsLayout.Parent = presetsBar

	local card = ReactiveFormulaCard.create(root, input.Text, { fontSize = 36, maxWidth = 520 })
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
		{ label = "Phase 2 placeholder", tex = [[c = \sqrt{a^2 + b^2}]] },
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
