--!strict
-- Compares the default fonts with Merriweather's old-style digits and with Source Sans Pro,
-- shows Creator Store Font.fromId FontSpec construction, and styles fraction bars
-- with a scoped custom "Rule" renderer.

local RhoTeX = require("../src")
local MathLayout = require("../src/MathLayout")

local SOURCE_SANS = "rbxasset://fonts/families/SourceSansPro.json"
local MERRIWEATHER = "rbxasset://fonts/families/Merriweather.json"

local TypographyAndRules = {}

function TypographyAndRules.makeSourceSansFonts(): RhoTeX.Fonts
	return {
		normal = { family = SOURCE_SANS },
		italic = { family = SOURCE_SANS, style = Enum.FontStyle.Italic },
		op = { family = SOURCE_SANS },
	}
end

-- Helper for Creator Store font asset IDs. Keep `family = ""` so `--!strict` is satisfied;
-- `MathLayout.resolveFontFace` uses `fontFace` directly when set.
function TypographyAndRules.makeCreatorStoreFont(
	assetId: number,
	weight: Enum.FontWeight?,
	style: Enum.FontStyle?
): MathLayout.FontSpec
	return {
		family = "",
		fontFace = Font.fromId(assetId, weight or Enum.FontWeight.Regular, style or Enum.FontStyle.Normal),
	}
end

-- Runs `fn` with a rounded accent-colored fraction bar ("Rule") handler, then always
-- restores the built-in handler even if `fn` errors.
function TypographyAndRules.withStyledFractionBar<T>(accentColor: Color3, fn: () -> T): T
	RhoTeX.registerRenderer("Rule", function()
		local bar = Instance.new("Frame")
		bar.BackgroundColor3 = accentColor
		bar.BackgroundTransparency = 0
		bar.BorderSizePixel = 0

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = bar

		return bar
	end)

	local ok, result = pcall(fn)
	RhoTeX.registerRenderer("Rule", nil)
	if not ok then
		error(result, 0)
	end
	return result
end

function TypographyAndRules.mount(container: Instance): () -> ()
	local root = Instance.new("ScrollingFrame")
	root.Name = "TypographyAndRulesExample"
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
	list.Padding = UDim.new(0, 14)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = root

	local views: { RhoTeX.View } = {}

	local function addCard(order: number, labelText: string, renderFn: (stage: Frame) -> RhoTeX.View)
		local card = Instance.new("Frame")
		card.LayoutOrder = order
		card.Size = UDim2.new(1, 0, 0, 114)
		card.BackgroundColor3 = Color3.fromRGB(30, 34, 44)
		card.BorderSizePixel = 0
		card.Parent = root

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 8)
		corner.Parent = card

		local label = Instance.new("TextLabel")
		label.Text = labelText
		label.FontFace = Font.fromEnum(Enum.Font.SourceSansSemibold)
		label.TextSize = 14
		label.TextColor3 = Color3.fromRGB(168, 178, 198)
		label.BackgroundTransparency = 1
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.Position = UDim2.fromOffset(14, 10)
		label.Size = UDim2.new(1, -28, 0, 18)
		label.AutoLocalize = false
		label.Parent = card

		local stage = Instance.new("Frame")
		stage.BackgroundTransparency = 1
		stage.Position = UDim2.fromOffset(14, 34)
		stage.Size = UDim2.new(1, -28, 1, -42)
		stage.Parent = card

		local view = renderFn(stage)
		view.root.AnchorPoint = Vector2.new(0, 0.5)
		view.root.Position = UDim2.fromScale(0, 0.5)
		table.insert(views, view)
	end

	local ink = Color3.fromRGB(242, 245, 252)

	addCard(1, "Default fonts: Merriweather letters with Guru digits", function(stage)
		return RhoTeX.render(stage, [[c = 299{,}792{,}458\;\mathrm{m/s}]], {
			fontSize = 32,
			color = ink,
		})
	end)

	addCard(2, "fonts.digit = Merriweather (old-style 3, 4, 5, 7, 9)", function(stage)
		return RhoTeX.render(stage, [[c = 299{,}792{,}458\;\mathrm{m/s}]], {
			fontSize = 32,
			color = ink,
			fonts = { digit = { family = MERRIWEATHER, weight = Enum.FontWeight.Light } },
		})
	end)

	addCard(3, "Source Sans Pro for letters and digits", function(stage)
		return RhoTeX.render(stage, [[c = 299{,}792{,}458\;\mathrm{m/s}]], {
			fontSize = 32,
			color = ink,
			fonts = TypographyAndRules.makeSourceSansFonts(),
		})
	end)

	addCard(4, "Compact scales (fracScale = 0.72, scriptScale = 0.62) + rounded cyan Rule", function(stage)
		return TypographyAndRules.withStyledFractionBar(Color3.fromRGB(76, 196, 255), function()
			return RhoTeX.render(stage, [[D_{\mathrm{net}} = D_{\mathrm{raw}} \cdot \frac{100}{100 + A}]], {
				fontSize = 32,
				color = ink,
				fonts = TypographyAndRules.makeSourceSansFonts(),
				fracScale = 0.72,
				scriptScale = 0.62,
			})
		end)
	end)

	return function()
		for _, view in ipairs(views) do
			view:unmount()
		end
		root:Destroy()
	end
end

return TypographyAndRules
