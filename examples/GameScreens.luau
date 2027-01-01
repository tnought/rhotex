--!strict
-- Six game screens with a formula in them. The formulas are built from the numbers the game itself uses, so players
-- always read what they get. A seventh use, a class board on a 3D part, is in WorldChalkboard.luau.

local formulaSlot = require("./FormulaSlot")

local INK = Color3.fromRGB(242, 245, 250)
local BUTTON = Color3.fromRGB(52, 60, 80)
local RIGHT, WRONG = Color3.fromRGB(38, 122, 76), Color3.fromRGB(150, 52, 56)

type Card = { frame: Frame, stage: Frame, footer: Frame }

local GameScreens = {}

-- 10640 becomes 10{,}640: without the braces, a comma in math has a space after it.
local function withThousands(value: number): string
	local text = string.format("%d", value)
	local found: number
	repeat
		text, found = string.gsub(text, "^(%d+)(%d%d%d)", "%1{,}%2")
	until found == 0
	return text
end

-- Two decimals, and 0.00 where rounding would give -0.00.
local function decimals(value: number): string
	return string.format("%.2f", math.round(value * 100) / 100 + 0)
end

function GameScreens.damage(armor: number): string
	local taken = math.floor(80 * 100 / (100 + armor))
	return string.format([[\left\lfloor 80 \times \frac{100}{100 + %d} \right\rfloor = %d]], armor, taken)
end

function GameScreens.price(levels: number): string
	local total = 0
	for level = 0, levels - 1 do
		total += 50 * 1.15 ^ level
	end
	local rounded = withThousands(math.round(total))
	return string.format([[\sum_{k=0}^{%d} 50 \times 1.15^{k} \approx %s]], levels - 1, rounded)
end

function GameScreens.petOdds(eggs: number): string
	local chance = 1 - (1 - 1 / 200) ^ eggs
	return string.format(
		[[1 - \left(1 - \frac{1}{200}\right)^{%d} \approx %d\%%]],
		eggs,
		math.round(chance * 100)
	)
end

function GameScreens.rotation(degrees: number): string
	local cos, sin = math.cos(math.rad(degrees)), math.sin(math.rad(degrees))
	return string.format(
		[[\begin{pmatrix} %s & %s \\ %s & %s \end{pmatrix}]],
		decimals(cos),
		decimals(-sin),
		decimals(sin),
		decimals(cos)
	)
end

GameScreens.QUESTION = [[\int_0^1 x^2 \, dx = {?}]]
GameScreens.ANSWERS = { [[\frac{1}{2}]], [[\frac{1}{3}]], [[\sqrt[3]{2}]] } -- the second is right
GameScreens.REWARD = [[\text{coins} = \begin{cases} 2x & \text{if VIP} \\ x & \text{otherwise} \end{cases}]]

local function addCorner(parent: GuiObject)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = parent
end

local function addArea(parent: Frame, position: UDim2, size: UDim2): Frame
	local area = Instance.new("Frame")
	area.BackgroundTransparency = 1
	area.Position = position
	area.Size = size
	area.Parent = parent
	return area
end

local function addCard(parent: Instance, order: number, title: string): Card
	local frame = Instance.new("Frame")
	frame.Name = title
	frame.LayoutOrder = order
	frame.BackgroundColor3 = Color3.fromRGB(32, 35, 44)
	frame.BorderSizePixel = 0
	frame.Parent = parent
	addCorner(frame)

	local heading = Instance.new("TextLabel")
	heading.Text = title
	heading.FontFace = Font.fromEnum(Enum.Font.SourceSansSemibold)
	heading.TextSize = 14
	heading.TextColor3 = Color3.fromRGB(165, 174, 192)
	heading.BackgroundTransparency = 1
	heading.TextXAlignment = Enum.TextXAlignment.Left
	heading.Position = UDim2.fromOffset(14, 10)
	heading.Size = UDim2.new(1, -28, 0, 18)
	heading.AutoLocalize = false
	heading.Parent = frame

	return {
		frame = frame,
		stage = addArea(frame, UDim2.fromOffset(12, 32), UDim2.new(1, -24, 1, -82)),
		footer = addArea(frame, UDim2.new(0, 12, 1, -48), UDim2.new(1, -24, 0, 38)),
	}
end

local function addButton(parent: Frame, text: string, position: UDim2, size: UDim2): TextButton
	local button = Instance.new("TextButton")
	button.Text = text
	button.FontFace = Font.fromEnum(Enum.Font.SourceSansSemibold)
	button.TextSize = 15
	button.TextColor3 = INK
	button.BackgroundColor3 = BUTTON
	button.BorderSizePixel = 0
	button.AutoLocalize = false
	button.Position = position
	button.Size = size
	button.Parent = parent
	addCorner(button)
	return button
end

function GameScreens.mount(container: Instance): () -> ()
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "GameScreens"
	scroll.Size = UDim2.fromScale(1, 1)
	scroll.BackgroundColor3 = Color3.fromRGB(22, 24, 30)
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
	grid.CellSize = UDim2.new(0.5, -10, 0, 164)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = scroll

	local slots: { formulaSlot.FormulaSlot } = {}

	-- A place for a formula in the middle of `stage`.
	local function addSlot(stage: GuiObject, fontSize: number): formulaSlot.FormulaSlot
		local slot = formulaSlot(stage, { fontSize = fontSize, color = INK })
		table.insert(slots, slot)
		return slot
	end

	-- A button that raises a number by `step`, and starts over after `last`.
	local function addStepper(
		card: Card,
		label: string,
		value: number,
		step: number,
		last: number,
		use: (number) -> ()
	)
		local button = addButton(card.footer, "", UDim2.new(), UDim2.fromScale(1, 1))
		local function update()
			button.Text = `{label}: {value}  (+{step})`
			use(value)
		end
		button.Activated:Connect(function()
			value = if value >= last then step else value + step
			update()
		end)
		update()
	end

	local tooltip = addCard(scroll, 1, "Damage tooltip")
	local damage = addSlot(tooltip.stage, 28)
	addStepper(tooltip, "Armor", 40, 20, 200, function(armor)
		damage.show(GameScreens.damage(armor))
	end)

	local shop = addCard(scroll, 2, "Price of many levels")
	local price = addSlot(shop.stage, 28)
	addStepper(shop, "Levels", 25, 25, 100, function(levels)
		price.show(GameScreens.price(levels))
	end)

	local odds = addCard(scroll, 3, "Pet odds")
	local chance = addSlot(odds.stage, 28)
	addStepper(odds, "Eggs", 300, 100, 1000, function(eggs)
		chance.show(GameScreens.petOdds(eggs))
	end)

	local quiz = addCard(scroll, 4, "Quiz")
	addSlot(quiz.stage, 30).show(GameScreens.QUESTION)
	for i, answer in ipairs(GameScreens.ANSWERS) do
		-- A formula lets clicks through to the button it's on.
		local button =
			addButton(quiz.footer, "", UDim2.new((i - 1) / 3, 4 * (i - 1), 0, 0), UDim2.new(1 / 3, -8, 1, 0))
		button.Activated:Connect(function()
			button.BackgroundColor3 = if i == 2 then RIGHT else WRONG
		end)
		addSlot(button, 16).show(answer)
	end

	local lab = addCard(scroll, 5, "Rotation lab")
	local block = addArea(lab.frame, UDim2.new(1, -36, 0, 8), UDim2.fromOffset(22, 22))
	block.BackgroundTransparency = 0
	block.BackgroundColor3 = Color3.fromRGB(245, 196, 48)
	block.BorderSizePixel = 0
	local top = addArea(block, UDim2.new(), UDim2.fromScale(1, 0.3)) -- to see where a quarter turn takes it
	top.BackgroundTransparency = 0
	top.BackgroundColor3 = Color3.fromRGB(150, 96, 20)
	top.BorderSizePixel = 0
	local matrix = addSlot(lab.stage, 28)
	addStepper(lab, "Angle", 30, 15, 345, function(degrees)
		block.Rotation = -degrees -- Roblox turns clockwise, a rotation matrix counterclockwise
		matrix.show(GameScreens.rotation(degrees))
	end)

	local reward = addCard(scroll, 6, "Daily reward")
	addSlot(reward.stage, 28).show(GameScreens.REWARD)

	return function()
		for _, slot in slots do
			slot.clear()
		end
		scroll:Destroy()
	end
end

return GameScreens
