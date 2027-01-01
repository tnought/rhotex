--!strict
-- Gallery of formulas: the six expressions shown in docs/example.png plus
-- practical Roblox game-UI equations (XP curve, armor mitigation, piecewise bonus, physics).

local RhoTeX = require("../src")
local fitFormula = require("./FitFormula")

export type FormulaEntry = {
	title: string,
	tex: string,
}

export type GalleryOptions = {
	theme: ("light" | "dark")?,
	set: ("classic" | "game")?,
	fontSize: number?,
}

local FormulaGallery = {}

FormulaGallery.CLASSIC_FORMULAS = {
	{ title = "Quadratic formula", tex = [[x = \frac{-b \pm \sqrt{b^2 - 4ac}}{2a}]] },
	{ title = "Derivative", tex = [[f'(x) = \lim_{h \to 0}\frac{f(x + h) - f(x)}{h}]] },
	{ title = "Basel problem", tex = [[\sum_{n=1}^{\infty} \frac{1}{n^2} = \frac{\pi^2}{6}]] },
	{ title = "Gaussian integral", tex = [[\int_{-\infty}^{\infty} e^{-x^2} \, dx = \sqrt{\pi}]] },
	{
		title = "Rotation",
		tex = [[R = \begin{pmatrix} \cos\theta & -\sin\theta \\ \sin\theta & \cos\theta \end{pmatrix}]],
	},
	{
		title = "Absolute value",
		tex = [[|x| = \begin{cases} x & \text{if } x \ge 0 \\ -x & \text{otherwise} \end{cases}]],
	},
} :: { FormulaEntry }

FormulaGallery.GAME_FORMULAS = {
	{ title = "XP progression curve", tex = [[\mathrm{XP}_n = 100 \cdot n^{1.5}]] },
	{
		title = "Armor damage reduction",
		tex = [[D_{\mathrm{net}} = D_{\mathrm{raw}} \cdot \frac{100}{100 + A}]],
	},
	{ title = "Piecewise combo bonus", tex = [[B(k) = \frac{k}{k + 10}\quad \text{if } k > 0]] },
	{ title = "Velocity with units", tex = [[v = \frac{\Delta x}{\Delta t}\;\mathrm{m/s}]] },
	{ title = "Critical expected damage", tex = [[E[D] = D_0 \cdot (1 + p_c \cdot (m_c - 1))]] },
	{ title = "Cooldown decay", tex = [[t_{\mathrm{cd}} = \frac{t_0}{1 + 0.01 \cdot H}\;\mathrm{s}]] },
} :: { FormulaEntry }

-- Renders a 2-column grid of formula cards inside `container` and returns a cleanup callback.
function FormulaGallery.mount(container: Instance, options: GalleryOptions?): () -> ()
	local theme = if options and options.theme then options.theme else "light"
	local setName = if options and options.set then options.set else "classic"
	local fontSize = if options and options.fontSize then options.fontSize else 30

	local isDark = theme == "dark"
	local bgColor = if isDark then Color3.fromRGB(22, 24, 30) else Color3.fromRGB(248, 249, 251)
	local cardColor = if isDark then Color3.fromRGB(32, 35, 44) else Color3.fromRGB(255, 255, 255)
	local borderColor = if isDark then Color3.fromRGB(54, 60, 74) else Color3.fromRGB(220, 224, 232)
	local titleColor = if isDark then Color3.fromRGB(165, 174, 192) else Color3.fromRGB(92, 100, 114)
	local inkColor = if isDark then Color3.fromRGB(242, 245, 250) else Color3.fromRGB(20, 22, 28)

	local entries = if setName == "game"
		then FormulaGallery.GAME_FORMULAS
		else FormulaGallery.CLASSIC_FORMULAS

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "FormulaGallery"
	scroll.Size = UDim2.fromScale(1, 1)
	scroll.BackgroundColor3 = bgColor
	scroll.BorderSizePixel = 0
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.new()
	scroll.ScrollBarThickness = 6
	scroll.Parent = container

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 16)
	padding.PaddingBottom = UDim.new(0, 16)
	padding.PaddingLeft = UDim.new(0, 16)
	padding.PaddingRight = UDim.new(0, 16)
	padding.Parent = scroll

	local grid = Instance.new("UIGridLayout")
	grid.CellPadding = UDim2.fromOffset(14, 14)
	grid.CellSize = UDim2.new(0.5, -10, 0, 148)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = scroll

	local views: { RhoTeX.View } = {}

	for index, entry in ipairs(entries) do
		local card = Instance.new("Frame")
		card.Name = `Card_{index}`
		card.LayoutOrder = index
		card.BackgroundColor3 = cardColor
		card.BorderSizePixel = 0
		card.ClipsDescendants = true
		card.Parent = scroll

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 10)
		corner.Parent = card

		local stroke = Instance.new("UIStroke")
		stroke.Color = borderColor
		stroke.Thickness = 1
		stroke.Parent = card

		local heading = Instance.new("TextLabel")
		heading.Name = "Title"
		heading.Text = entry.title
		heading.FontFace = Font.fromEnum(Enum.Font.SourceSansSemibold)
		heading.TextSize = 14
		heading.TextColor3 = titleColor
		heading.BackgroundTransparency = 1
		heading.TextXAlignment = Enum.TextXAlignment.Left
		heading.Position = UDim2.fromOffset(14, 10)
		heading.Size = UDim2.new(1, -28, 0, 18)
		heading.AutoLocalize = false
		heading.Parent = card

		local stage = Instance.new("Frame")
		stage.Name = "Stage"
		stage.BackgroundTransparency = 1
		stage.Position = UDim2.fromOffset(12, 32)
		stage.Size = UDim2.new(1, -24, 1, -42)
		stage.Parent = card

		local view = RhoTeX.render(stage, entry.tex, {
			fontSize = fontSize,
			color = inkColor,
		})
		fitFormula(view)
		table.insert(views, view)
	end

	return function()
		for _, view in ipairs(views) do
			view:unmount()
		end
		scroll:Destroy()
	end
end

return FormulaGallery
