--!strict
-- Aligns a rendered RhoTeX formula inline with a Roblox TextLabel on their shared baseline
-- using `labelBaselineY - view.box.ascent`.

local TextService = game:GetService("TextService")

local RhoTeX = require("../src")

local ASCENT_RATIO = 0.78
-- The font RhoTeX uses for letters, so the words match the formula.
local TEXT_FONT = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Light)

export type InlineOptions = {
	fontSize: number?,
	color: Color3?,
	showGuide: boolean?,
}

export type InlineRow = {
	frame: Frame,
	view: RhoTeX.View,
	guide: Frame,
	destroy: () -> (),
}

local InlineBaseline = {}

local function measureLabel(text: string, fontSize: number): Vector2
	local params = Instance.new("GetTextBoundsParams")
	params.Text = text
	params.Font = TEXT_FONT
	params.Size = fontSize
	params.Width = 0
	local ok, bounds = pcall(function()
		return TextService:GetTextBoundsAsync(params)
	end)
	if ok and bounds then
		return bounds
	end
	return Vector2.new(math.ceil(#text * fontSize * 0.55), fontSize)
end

-- Mounts `<prefix> <formula>` aligned on one baseline and returns the row handle.
function InlineBaseline.mountInline(
	container: Instance,
	prefix: string,
	tex: string,
	options: InlineOptions?
): InlineRow
	local fontSize = if options and options.fontSize then options.fontSize else 26
	local color = if options and options.color then options.color else Color3.fromRGB(24, 28, 36)
	local showGuide = if options and options.showGuide ~= nil then options.showGuide else false

	local labelBounds = measureLabel(prefix, fontSize)
	local labelAscent = math.round(labelBounds.Y * ASCENT_RATIO)
	local labelDescent = labelBounds.Y - labelAscent

	local row = Instance.new("Frame")
	row.Name = "InlineMathRow"
	row.BackgroundTransparency = 1
	row.Parent = container

	local view = RhoTeX.render(row, tex, {
		fontSize = fontSize,
		color = color,
	})

	-- Pick a shared baseline tall enough for both the TextLabel and the formula's ascent.
	local sharedBaselineY = math.max(labelAscent, view.box.ascent)
	local totalHeight = sharedBaselineY + math.max(labelDescent, view.box.descent)
	local gap = 6

	local label = Instance.new("TextLabel")
	label.Name = "Prefix"
	label.Text = prefix
	label.FontFace = TEXT_FONT
	label.TextSize = fontSize
	label.TextColor3 = color
	label.BackgroundTransparency = 1
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Top
	label.Position = UDim2.fromOffset(0, sharedBaselineY - labelAscent)
	label.Size = UDim2.fromOffset(math.ceil(labelBounds.X), math.ceil(labelBounds.Y))
	label.AutoLocalize = false
	label.Parent = row

	view.root.Position = UDim2.fromOffset(math.ceil(labelBounds.X) + gap, sharedBaselineY - view.box.ascent)
	row.Size = UDim2.fromOffset(math.ceil(labelBounds.X) + gap + view.box.width, totalHeight)

	local guide = Instance.new("Frame")
	guide.Name = "BaselineGuide"
	guide.BackgroundColor3 = Color3.fromRGB(235, 68, 68)
	guide.BackgroundTransparency = 0.25
	guide.BorderSizePixel = 0
	guide.Position = UDim2.fromOffset(0, sharedBaselineY)
	guide.Size = UDim2.new(1, 0, 0, 1)
	guide.Visible = showGuide
	guide.ZIndex = 10
	guide.Parent = row

	return {
		frame = row,
		view = view,
		guide = guide,
		destroy = function()
			view:unmount()
			row:Destroy()
		end,
	}
end

function InlineBaseline.mount(container: Instance): () -> ()
	local root = Instance.new("ScrollingFrame")
	root.Name = "InlineBaselineExample"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundColor3 = Color3.fromRGB(248, 249, 251)
	root.BorderSizePixel = 0
	root.AutomaticCanvasSize = Enum.AutomaticSize.Y
	root.CanvasSize = UDim2.new()
	root.ScrollBarThickness = 6
	root.Parent = container

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 24)
	padding.PaddingBottom = UDim.new(0, 24)
	padding.PaddingLeft = UDim.new(0, 24)
	padding.PaddingRight = UDim.new(0, 24)
	padding.Parent = root

	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 20)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = root

	local showGuide = true
	local toggle = Instance.new("TextButton")
	toggle.LayoutOrder = 1
	toggle.Size = UDim2.fromOffset(210, 32)
	toggle.BackgroundColor3 = Color3.fromRGB(36, 42, 54)
	toggle.BorderSizePixel = 0
	toggle.FontFace = Font.fromEnum(Enum.Font.SourceSansSemibold)
	toggle.TextSize = 14
	toggle.TextColor3 = Color3.new(1, 1, 1)
	toggle.Text = "Baseline guide: ON"
	toggle.AutoLocalize = false
	toggle.Parent = root

	local toggleCorner = Instance.new("UICorner")
	toggleCorner.CornerRadius = UDim.new(0, 6)
	toggleCorner.Parent = toggle

	local samples = {
		{ prefix = "Energy equals", tex = [[E = mc^2]] },
		{ prefix = "Gravitational pull:", tex = [[F = G\frac{m_1 m_2}{r^2}]] },
		{ prefix = "Continued fraction:", tex = [[\phi = 1 + \frac{1}{1 + \frac{1}{1 + \cdots}}]] },
	}

	local rows: { InlineRow } = {}
	-- Before the rows are drawn, because that can wait for a font.
	local conn = toggle.Activated:Connect(function()
		showGuide = not showGuide
		toggle.Text = if showGuide then "Baseline guide: ON" else "Baseline guide: OFF"
		for _, row in ipairs(rows) do
			row.guide.Visible = showGuide
		end
	end)

	for index, sample in ipairs(samples) do
		local row = InlineBaseline.mountInline(root, sample.prefix, sample.tex, {
			fontSize = 28,
			showGuide = showGuide,
		})
		row.frame.LayoutOrder = index + 1
		table.insert(rows, row)
	end

	return function()
		conn:Disconnect()
		for _, row in ipairs(rows) do
			row.destroy()
		end
		root:Destroy()
	end
end

return InlineBaseline
