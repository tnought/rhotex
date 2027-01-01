--!strict
-- Interactive Roblox Studio showcase mounting every RhoTeX example in a tabbed window
-- alongside the 3D SurfaceGui chalkboard and BillboardGui overhead tag in Workspace.

local Players = game:GetService("Players")

local CustomFallbackRenderer = require("./CustomFallbackRenderer")
local FormulaGallery = require("./FormulaGallery")
local GameScreens = require("./GameScreens")
local HeadlessValidation = require("./HeadlessValidation")
local InlineBaseline = require("./InlineBaseline")
local PlayerFormulaBoardClient = require("./PlayerFormulaBoardClient")
local ReactiveFormulaCard = require("./ReactiveFormulaCard")
local TypographyAndRules = require("./TypographyAndRules")
local WorldChalkboard = require("./WorldChalkboard")

type TabSpec = {
	title: string,
	mount: (container: Instance) -> () -> (),
}

local StudioShowcase = {}

function StudioShowcase.start(): () -> ()
	local player = Players.LocalPlayer

	local cleanupWorld = WorldChalkboard.mountInWorkspace(CFrame.new(0, 0, 0))

	local gui = Instance.new("ScreenGui")
	gui.Name = "RhoTeXStudioShowcase"
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 1 -- above the joystick and the jump button on phones
	gui.Parent = player:WaitForChild("PlayerGui")

	local toggleButton = Instance.new("TextButton")
	toggleButton.Name = "ToggleShowcase"
	toggleButton.AnchorPoint = Vector2.new(1, 0)
	toggleButton.Position = UDim2.new(1, -16, 0, 8)
	toggleButton.Size = UDim2.fromOffset(156, 30)
	toggleButton.BackgroundColor3 = Color3.fromRGB(30, 35, 46)
	toggleButton.BorderSizePixel = 0
	toggleButton.FontFace = Font.fromEnum(Enum.Font.SourceSansSemibold)
	toggleButton.TextSize = 14
	toggleButton.TextColor3 = Color3.fromRGB(236, 240, 248)
	toggleButton.Text = "Hide 2D Showcase"
	toggleButton.AutoLocalize = false
	toggleButton.ZIndex = 20
	toggleButton.Parent = gui

	local toggleCorner = Instance.new("UICorner")
	toggleCorner.CornerRadius = UDim.new(0, 8)
	toggleCorner.Parent = toggleButton

	local window = Instance.new("Frame")
	window.Name = "ShowcaseWindow"
	window.AnchorPoint = Vector2.new(0.5, 0)
	window.Position = UDim2.new(0.5, 0, 0, 46)
	window.Size = UDim2.new(1, -32, 1, -58)
	window.BackgroundColor3 = Color3.fromRGB(16, 18, 24)
	window.BorderSizePixel = 0
	window.ClipsDescendants = true
	window.Parent = gui

	local windowMaxSize = Instance.new("UISizeConstraint")
	windowMaxSize.MaxSize = Vector2.new(920, 560)
	windowMaxSize.Parent = window

	local windowCorner = Instance.new("UICorner")
	windowCorner.CornerRadius = UDim.new(0, 12)
	windowCorner.Parent = window

	local windowStroke = Instance.new("UIStroke")
	windowStroke.Color = Color3.fromRGB(56, 62, 78)
	windowStroke.Thickness = 1
	windowStroke.Parent = window

	-- Keeps the square panels inside the rounded corners. A CanvasGroup would cut them off, but can blur the text.
	local windowPad = Instance.new("UIPadding")
	windowPad.PaddingTop = UDim.new(0, 4)
	windowPad.PaddingBottom = UDim.new(0, 4)
	windowPad.PaddingLeft = UDim.new(0, 4)
	windowPad.PaddingRight = UDim.new(0, 4)
	windowPad.Parent = window

	local sidebar = Instance.new("ScrollingFrame") -- for phones, which are too low for all the tabs
	sidebar.Name = "Sidebar"
	sidebar.Size = UDim2.new(0, 210, 1, 0)
	sidebar.BackgroundColor3 = Color3.fromRGB(24, 27, 36)
	sidebar.BorderSizePixel = 0
	sidebar.AutomaticCanvasSize = Enum.AutomaticSize.Y
	sidebar.CanvasSize = UDim2.new()
	sidebar.ScrollBarThickness = 4
	sidebar.Parent = window

	local sidebarPad = Instance.new("UIPadding")
	sidebarPad.PaddingTop = UDim.new(0, 16)
	sidebarPad.PaddingLeft = UDim.new(0, 12)
	sidebarPad.PaddingRight = UDim.new(0, 12)
	sidebarPad.Parent = sidebar

	local sidebarList = Instance.new("UIListLayout")
	sidebarList.Padding = UDim.new(0, 6)
	sidebarList.SortOrder = Enum.SortOrder.LayoutOrder
	sidebarList.Parent = sidebar

	local header = Instance.new("TextLabel")
	header.LayoutOrder = 0
	header.Size = UDim2.new(1, 0, 0, 28)
	header.BackgroundTransparency = 1
	header.FontFace = Font.fromEnum(Enum.Font.SourceSansBold)
	header.TextSize = 18
	header.TextColor3 = Color3.fromRGB(244, 247, 252)
	header.TextXAlignment = Enum.TextXAlignment.Left
	header.Text = "RhoTeX Examples"
	header.AutoLocalize = false
	header.Parent = sidebar

	local content = Instance.new("Frame")
	content.Name = "Content"
	content.Position = UDim2.fromOffset(210, 0)
	content.Size = UDim2.new(1, -210, 1, 0)
	content.BackgroundTransparency = 1
	content.ClipsDescendants = true
	content.Parent = window

	local tabs: { TabSpec } = {
		{
			title = "1. Gallery (Classic)",
			mount = function(container)
				return FormulaGallery.mount(container, { theme = "light", set = "classic", fontSize = 30 })
			end,
		},
		{
			title = "2. Gallery (Game UI)",
			mount = function(container)
				return FormulaGallery.mount(container, { theme = "dark", set = "game", fontSize = 28 })
			end,
		},
		{
			title = "3. Game Screens",
			mount = GameScreens.mount,
		},
		{
			title = "4. Reactive & Errors",
			mount = ReactiveFormulaCard.mount,
		},
		{
			title = "5. Inline Baseline",
			mount = InlineBaseline.mount,
		},
		{
			title = "6. Fonts & Rules",
			mount = TypographyAndRules.mount,
		},
		{
			title = "7. Custom Fallback",
			mount = CustomFallbackRenderer.mount,
		},
		{
			title = "8. Player Board",
			mount = PlayerFormulaBoardClient.mount,
		},
		{
			title = "9. Headless Parser",
			mount = HeadlessValidation.mount,
		},
	}

	local activePage: Frame? = nil
	local activeCleanup: (() -> ())? = nil
	local buttons: { TextButton } = {}
	local connections: { RBXScriptConnection } = {}

	local function closePage()
		if activeCleanup then
			activeCleanup()
			activeCleanup = nil
		end
		if activePage then
			activePage:Destroy()
			activePage = nil
		end
	end

	local function selectTab(index: number)
		closePage()

		for i, button in ipairs(buttons) do
			if i == index then
				button.BackgroundColor3 = Color3.fromRGB(52, 118, 226)
				button.TextColor3 = Color3.new(1, 1, 1)
			else
				button.BackgroundColor3 = Color3.fromRGB(34, 38, 50)
				button.TextColor3 = Color3.fromRGB(206, 214, 228)
			end
		end

		-- Each page has a frame of its own, because it can still be waiting for a font when another tab is picked.
		local page = Instance.new("Frame")
		page.Name = "Page"
		page.Size = UDim2.fromScale(1, 1)
		page.BackgroundTransparency = 1
		page.Parent = content
		activePage = page

		local cleanup = tabs[index].mount(page)
		if activePage == page then
			activeCleanup = cleanup
		else
			cleanup()
		end
	end

	for index, tab in ipairs(tabs) do
		local button = Instance.new("TextButton")
		button.Name = `Tab_{index}`
		button.LayoutOrder = index
		button.Size = UDim2.new(1, 0, 0, 36)
		button.BackgroundColor3 = Color3.fromRGB(34, 38, 50)
		button.BorderSizePixel = 0
		button.FontFace = Font.fromEnum(Enum.Font.SourceSansSemibold)
		button.TextSize = 14
		button.TextColor3 = Color3.fromRGB(206, 214, 228)
		button.TextXAlignment = Enum.TextXAlignment.Left
		button.Text = tab.title
		button.AutoLocalize = false
		button.Parent = sidebar

		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 10)
		pad.Parent = button

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 6)
		corner.Parent = button

		table.insert(buttons, button)
		table.insert(
			connections,
			button.Activated:Connect(function()
				selectTab(index)
			end)
		)
	end

	local hint = Instance.new("TextLabel")
	hint.LayoutOrder = 99
	hint.Size = UDim2.new(1, 0, 0, 60)
	hint.BackgroundTransparency = 1
	hint.FontFace = Font.fromEnum(Enum.Font.SourceSans)
	hint.TextSize = 13
	hint.TextWrapped = true
	hint.TextColor3 = Color3.fromRGB(142, 152, 174)
	hint.TextXAlignment = Enum.TextXAlignment.Left
	hint.TextYAlignment = Enum.TextYAlignment.Top
	hint.Text = "Hide the 2D panel to inspect the 3D SurfaceGui chalkboard and BillboardGui tag in Workspace."
	hint.AutoLocalize = false
	hint.Parent = sidebar

	table.insert(
		connections,
		toggleButton.Activated:Connect(function()
			window.Visible = not window.Visible
			toggleButton.Text = if window.Visible then "Hide 2D Showcase" else "Show 2D Showcase"
		end)
	)

	selectTab(1)

	return function()
		for _, conn in ipairs(connections) do
			conn:Disconnect()
		end
		closePage()
		cleanupWorld()
		gui:Destroy()
	end
end

return StudioShowcase
