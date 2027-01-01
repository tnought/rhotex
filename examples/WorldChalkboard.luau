--!strict
-- 3D world rendering examples:
-- 1. A classroom chalkboard Part using a SurfaceGui.
-- 2. An overhead BillboardGui label using a scoped "Text" renderer that adds UIStroke
--    so light formulas stay readable against 3D sky and lighting.

local Workspace = game:GetService("Workspace")

local RhoTeX = require("../src")
local MathLayout = require("../src/MathLayout")

local WorldChalkboard = {}

-- Runs `fn` with a "Text" renderer that outlines every glyph with UIStroke, then restores the default.
local function withOutlinedText<T>(strokeColor: Color3, strokeThickness: number, fn: () -> T): T
	RhoTeX.registerRenderer("Text", function(box, context)
		local payload = box.payload
		local label = Instance.new("TextLabel")
		label.Text = payload.text
		label.FontFace = MathLayout.resolveFontFace(payload.font)
		label.TextSize = payload.fontSize
		label.TextColor3 = context.color
		label.BackgroundTransparency = 1
		label.BorderSizePixel = 0
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.TextYAlignment = Enum.TextYAlignment.Top
		label.RichText = false
		label.TextWrapped = false
		label.TextScaled = false
		label.AutoLocalize = false

		local stroke = Instance.new("UIStroke")
		stroke.Color = strokeColor
		stroke.Thickness = strokeThickness
		stroke.Parent = label

		return label
	end)

	local ok, result = pcall(fn)
	RhoTeX.registerRenderer("Text", nil)
	if not ok then
		error(result, 0)
	end
	return result
end

-- Creates an anchored chalkboard Part with formulas rendered onto its front SurfaceGui.
function WorldChalkboard.mountChalkboard(parent: Instance, cframe: CFrame): { part: Part, destroy: () -> () }
	local board = Instance.new("Part")
	board.Name = "RhoTeXChalkboard"
	board.Anchored = true
	board.Size = Vector3.new(12, 6, 0.4)
	board.CFrame = cframe
	board.Color = Color3.fromRGB(28, 44, 38)
	board.Material = Enum.Material.SmoothPlastic
	board.Parent = parent

	local surface = Instance.new("SurfaceGui")
	surface.Name = "ChalkSurface"
	surface.Face = Enum.NormalId.Front
	surface.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	surface.PixelsPerStud = 64
	surface.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	surface.LightInfluence = 0.15
	surface.Parent = board

	local backdrop = Instance.new("Frame")
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Color3.fromRGB(26, 42, 36)
	backdrop.BorderSizePixel = 0
	backdrop.Parent = surface

	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 28)
	pad.PaddingLeft = UDim.new(0, 36)
	pad.Parent = backdrop

	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 24)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = backdrop

	local chalk = Color3.fromRGB(242, 246, 238)
	local views: { RhoTeX.View } = {}

	local lines = {
		[[x = \frac{-b \pm \sqrt{b^2 - 4ac}}{2a}]],
		[[f'(x) = \lim_{h \to 0}\frac{f(x + h) - f(x)}{h}]],
	}
	for index, tex in ipairs(lines) do
		local view = RhoTeX.render(backdrop, tex, {
			fontSize = 64,
			color = chalk,
		})
		view.root.LayoutOrder = index
		table.insert(views, view)
	end

	return {
		part = board,
		destroy = function()
			for _, view in ipairs(views) do
				view:unmount()
			end
			board:Destroy()
		end,
	}
end

-- Mounts a floating BillboardGui above `adornee` using outlined glyphs for readability over 3D scenes.
function WorldChalkboard.mountOverheadTag(
	adornee: BasePart,
	tex: string
): { gui: BillboardGui, destroy: () -> () }
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "FormulaOverheadTag"
	billboard.Adornee = adornee
	billboard.Size = UDim2.fromOffset(300, 96)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, 3.2, 0)
	billboard.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	billboard.AlwaysOnTop = false
	billboard.Parent = adornee

	local view = withOutlinedText(Color3.fromRGB(16, 18, 24), 2, function()
		return RhoTeX.render(billboard, tex, {
			fontSize = 34,
			color = Color3.fromRGB(255, 244, 186),
		})
	end)
	view.root.AnchorPoint = Vector2.new(0.5, 0.5)
	view.root.Position = UDim2.fromScale(0.5, 0.5)

	return {
		gui = billboard,
		destroy = function()
			view:unmount()
			billboard:Destroy()
		end,
	}
end

-- Places both 3D examples inside Workspace in front of `origin` (defaults to the showcase spawn).
function WorldChalkboard.mountInWorkspace(origin: CFrame?): () -> ()
	local base = origin or CFrame.new(0, 0, 0)
	local folder = Instance.new("Folder")
	folder.Name = "RhoTeXWorldExamples"
	folder.Parent = Workspace

	local chalkboard =
		WorldChalkboard.mountChalkboard(folder, base * CFrame.new(0, 4.5, -14) * CFrame.Angles(0, math.pi, 0))

	local pedestal = Instance.new("Part")
	pedestal.Name = "OverheadMarker"
	pedestal.Anchored = true
	pedestal.Size = Vector3.new(2, 2, 2)
	pedestal.CFrame = base * CFrame.new(9, 1, -12)
	pedestal.Color = Color3.fromRGB(64, 112, 186)
	pedestal.Material = Enum.Material.SmoothPlastic
	pedestal.Parent = folder

	local tag = WorldChalkboard.mountOverheadTag(pedestal, [[\mathrm{XP}_n = 100 \cdot n^{1.5}]])

	return function()
		tag.destroy()
		chalkboard.destroy()
		folder:Destroy()
	end
end

return WorldChalkboard
