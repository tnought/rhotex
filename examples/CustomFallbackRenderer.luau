--!strict
-- Commands of your own, with a "Fallback" handler that draws them and a function that measures them:
-- 1. Replaces a custom command (\coin) with a drawn badge (swap for ImageLabel + rbxassetid:// in production).
-- 2. Draws a command with an argument (\key{E}) as a keycap, from the source in `box.payload.rawTex`.
-- 3. Gives the badge another size in one formula.
-- The cards pass both in the options of each formula. To have the commands in every formula of your game, call
-- CustomFallbackRenderer.register() once when it starts.

local MathLayout = require("../src/MathLayout")
local RhoTeX = require("../src")

local KEY_PATTERN = "^\\key{(.*)}$"

local CustomFallbackRenderer = {}

local function renderFallbackBadge(box: RhoTeX.Box, context: RhoTeX.RenderContext): GuiObject?
	local rawTex = box.payload.rawTex
	if type(rawTex) ~= "string" then
		return nil
	end

	-- Custom game icon command: replace this Frame with an ImageLabel + "rbxassetid://..." when you have an asset.
	if rawTex == "\\coin" then
		local coin = Instance.new("Frame")
		coin.BackgroundColor3 = Color3.fromRGB(245, 196, 48)
		coin.BorderSizePixel = 0

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = coin

		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.fromRGB(168, 114, 12)
		stroke.Thickness = 2
		stroke.Parent = coin

		local emblem = Instance.new("TextLabel")
		emblem.Size = UDim2.fromScale(1, 1)
		emblem.BackgroundTransparency = 1
		emblem.FontFace = Font.fromEnum(Enum.Font.SourceSansBold)
		emblem.TextSize = math.max(10, math.round(box.payload.fontSize * 0.65))
		emblem.TextColor3 = Color3.fromRGB(122, 76, 8)
		emblem.Text = "C"
		emblem.AutoLocalize = false
		emblem.Parent = coin

		return coin
	end

	-- A command comes with its argument: rawTex is \key{E} here.
	local key = string.match(rawTex, KEY_PATTERN)
	if key then
		local cap = Instance.new("TextLabel")
		cap.BackgroundColor3 = Color3.fromRGB(64, 74, 100)
		cap.BorderSizePixel = 0
		cap.FontFace = Font.fromEnum(Enum.Font.SourceSansBold)
		cap.TextSize = math.max(10, math.round(box.payload.fontSize * 0.72))
		cap.TextColor3 = context.color
		cap.Text = key
		cap.AutoLocalize = false

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 6)
		corner.Parent = cap

		return cap
	end

	-- Return nil so all other Fallback boxes keep the built-in monospace renderer.
	return nil
end

local function measureFallbackBadge(rawTex: string, fontSize: number): MathLayout.FallbackMetrics?
	if rawTex == "\\coin" then
		local size = math.round(fontSize * 0.9)
		return {
			width = size,
			ascent = math.round(size * 0.8),
			descent = size - math.round(size * 0.8),
		}
	end

	local key = string.match(rawTex, KEY_PATTERN)
	if key then
		return {
			width = math.round((0.55 + 0.45 * #key) * fontSize),
			ascent = math.round(fontSize * 0.8),
			descent = math.round(fontSize * 0.2),
		}
	end

	return nil
end

function CustomFallbackRenderer.register()
	RhoTeX.registerRenderer("Fallback", renderFallbackBadge, measureFallbackBadge)
end

function CustomFallbackRenderer.mount(container: Instance): () -> ()
	local root = Instance.new("ScrollingFrame")
	root.Name = "CustomFallbackExample"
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
	local ink = Color3.fromRGB(240, 244, 252)

	local function addCard(order: number, title: string, renderFn: (stage: Frame) -> RhoTeX.View)
		local card = Instance.new("Frame")
		card.LayoutOrder = order
		card.Size = UDim2.new(1, 0, 0, 110)
		card.BackgroundColor3 = Color3.fromRGB(30, 34, 44)
		card.BorderSizePixel = 0
		card.Parent = root

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 8)
		corner.Parent = card

		local heading = Instance.new("TextLabel")
		heading.Text = title
		heading.FontFace = Font.fromEnum(Enum.Font.SourceSansSemibold)
		heading.TextSize = 14
		heading.TextColor3 = Color3.fromRGB(168, 178, 198)
		heading.BackgroundTransparency = 1
		heading.TextXAlignment = Enum.TextXAlignment.Left
		heading.Position = UDim2.fromOffset(14, 10)
		heading.Size = UDim2.new(1, -28, 0, 18)
		heading.AutoLocalize = false
		heading.Parent = card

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

	local renderers: RhoTeX.Renderers = { Fallback = renderFallbackBadge }

	addCard(
		1,
		"A command of your own, \\coin: a Fallback handler and a function that measures it",
		function(stage)
			return RhoTeX.render(stage, [[5\,\coin + 3\,\coin = 8\,\coin]], {
				fontSize = 32,
				color = ink,
				renderers = renderers,
				measureFallback = measureFallbackBadge,
			})
		end
	)

	addCard(2, "A command with an argument, read from box.payload.rawTex: \\key{E}", function(stage)
		return RhoTeX.render(stage, [[\text{Hold }\key{E}\text{ for }0.5\;\mathrm{s}]], {
			fontSize = 32,
			color = ink,
			renderers = renderers,
			measureFallback = measureFallbackBadge,
		})
	end)

	addCard(3, "The same handler with another options.measureFallback: a wider coin", function(stage)
		return RhoTeX.render(stage, [[1\,\coin = 100\;\mathrm{pts}]], {
			fontSize = 32,
			color = ink,
			renderers = renderers,
			measureFallback = function(rawTex: string, fontSize: number): MathLayout.FallbackMetrics?
				if rawTex ~= "\\coin" then
					return nil
				end
				return {
					width = math.round(fontSize * 1.35),
					ascent = math.round(fontSize * 0.8),
					descent = math.round(fontSize * 0.2),
				}
			end,
		})
	end)

	return function()
		for _, view in ipairs(views) do
			view:unmount()
		end
		root:Destroy()
	end
end

return CustomFallbackRenderer
