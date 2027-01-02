--!strict

local RhoTeX = require("../src")
local MathLayout = require("../src/MathLayout")
local MathRenderer = require("../src/MathRenderer")
local MathParser = require("../src/MathParser")

type Box = RhoTeX.Box

local passed = 0
local failed = 0
local failures: { string } = {}

local function assertTrue(cond: boolean, message: string)
	if not cond then
		error(message, 2)
	end
end

local function assertEq(actual: any, expected: any, label: string)
	if actual ~= expected then
		error(string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual)), 2)
	end
end

local function runTest(name: string, fn: () -> ())
	local ok, err = pcall(fn :: () -> ...any)
	if ok then
		passed += 1
	else
		failed += 1
		table.insert(failures, string.format("[FAIL] %s -> %s", name, tostring(err)))
	end
end

local function withRegistration(kind: string, fn: () -> ())
	local ok, err = pcall(fn :: () -> ...any)
	RhoTeX.registerRenderer(kind, nil)
	if not ok then
		error(err, 0)
	end
end

local function expectError(fn: () -> (), fragment: string)
	local ok, err = pcall(fn :: () -> ...any)
	assertTrue(not ok, "expected an error mentioning " .. fragment)
	assertTrue(string.find(tostring(err), fragment, 1, true) ~= nil, "unexpected error: " .. tostring(err))
end

local function fakeMeasure(text: string, _font: MathLayout.FontSpec, size: number): MathLayout.TextMetrics
	return { width = math.ceil((utf8.len(text) or #text) * size / 2), height = size }
end

local color = Color3.new(0.5, 0.25, 1)
local options: RhoTeX.RenderOptions = { measureText = fakeMeasure, color = color }

local function childrenOf(box: Box): { Box }
	return box.children or error("expected children", 2)
end

local function checkPlacement(box: Box, object: GuiObject)
	assertEq(object.Position, UDim2.fromOffset(box.x, box.y), box.kind .. " position")
	assertEq(object.Size, UDim2.fromOffset(box.width, box.ascent + box.descent), box.kind .. " size")
end

local function checkLabel(box: Box, object: GuiObject)
	assertTrue(object:IsA("TextLabel"), "expected TextLabel")
	local label = object :: TextLabel
	assertEq(label.Text, box.payload.text, "text")
	assertEq(label.FontFace, MathLayout.resolveFontFace(box.payload.font), "font")
	assertEq(label.TextSize, box.payload.fontSize, "size")
	assertEq(label.TextColor3, color, "color")
	assertEq(label.BackgroundTransparency, 1, "background")
	assertEq(label.BorderSizePixel, 0, "border")
	assertEq(label.TextXAlignment, Enum.TextXAlignment.Left, "horizontal alignment")
	assertEq(label.TextYAlignment, Enum.TextYAlignment.Top, "vertical alignment")
	assertEq(label.RichText, false, "rich text")
	assertEq(label.TextWrapped, false, "wrapping")
	assertEq(label.TextScaled, false, "scaling")
	assertEq(label.AutoLocalize, false, "localization")
end

runTest("Text draws a plain label with the measured font", function()
	local view = RhoTeX.render(Instance.new("Frame"), "x", options)
	checkLabel(view.box, view.root)
end)

runTest("Fallback draws the layout's single line of text", function()
	local view = RhoTeX.render(Instance.new("Frame"), "\\foo{a\n b}", options)
	checkLabel(view.box, view.root)
end)

local large: RhoTeX.RenderOptions = { measureText = fakeMeasure, color = color, fontSize = 80 }

-- The object that draws a sign larger than 100, and what enlarges it. Both are in a frame as large as the sign.
local function findEnlarged(view: RhoTeX.View): (Box, GuiObject, UIScale)
	local box, frame = childrenOf(view.box)[1], view.root:GetChildren()[1] :: GuiObject
	assertEq(box.payload.fontSize, 147, "size of the sign")
	checkPlacement(box, frame)
	assertEq(frame.BackgroundTransparency, 1, "background")
	local holder = frame:GetChildren()[1] :: GuiObject
	assertEq(holder.BackgroundTransparency, 1, "background inside")
	local scale = holder:FindFirstChildOfClass("UIScale") :: UIScale
	local object = holder:FindFirstChildWhichIsA("GuiObject") :: GuiObject
	assertTrue(math.abs(scale.Scale - 1.47) < 0.001, "enlarged to the size of the sign")
	assertTrue(math.abs(holder.Size.X.Scale * 1.47 - 1) < 0.001, "as wide as its box")
	assertTrue(math.abs(holder.Size.Y.Scale * 1.47 - 1) < 0.001, "as tall as its box")
	return box, object, scale
end

runTest(
	"Text larger than 100 is drawn at 100 and enlarged, because Roblox draws none that is larger",
	function()
		local _, object = findEnlarged(RhoTeX.render(Instance.new("Frame"), "\\sim", large))
		local label = object :: TextLabel
		assertEq(label.Text, "~", "text")
		assertEq(label.TextSize, 100, "text size")
		assertEq(label.TextColor3, color, "color")
		assertEq(label.Position, UDim2.fromOffset(0, 0), "position")
	end
)

runTest("a Text handler gets at most 100 too, and what it returns is enlarged", function()
	for _, returnsNil in ipairs({ false, true }) do
		local seen: { Box } = {}
		local own = table.clone(large)
		own.renderers = {
			Text = function(box: Box)
				table.insert(seen, box)
				return if returnsNil then nil else Instance.new("TextButton")
			end,
		}
		local box, object = findEnlarged(RhoTeX.render(Instance.new("Frame"), "\\sim", own))
		assertEq(#seen, 1, "calls")
		assertEq(seen[1].payload.fontSize, 100, "text size")
		assertEq(seen[1].payload.text, "~", "text")
		assertEq(seen[1].payload.font, box.payload.font, "font")
		for _, side in ipairs({ "width", "ascent", "descent" }) do
			assertEq((seen[1] :: any)[side], math.round((box :: any)[side] / 1.47), side)
		end
		assertEq(object.ClassName, if returnsNil then "TextLabel" else "TextButton", "class")
	end
end)

runTest("a sign with thicker lines gets an outline in its own color, and only then", function()
	local function outlineOf(tex: string, size: number, lineThickness: number?): (UIStroke?, number)
		local own: RhoTeX.RenderOptions =
			{ measureText = fakeMeasure, color = color, fontSize = size, lineThickness = lineThickness }
		local root = RhoTeX.render(Instance.new("Frame"), tex, own).root
		local label = if root:IsA("TextLabel")
			then root
			else root:FindFirstChildWhichIsA("TextLabel", true) :: TextLabel
		local scale = root:FindFirstChildWhichIsA("UIScale", true)
		return label:FindFirstChildOfClass("UIStroke"), if scale then scale.Scale else 1
	end
	assertEq(outlineOf("=", 50), nil, "none by default")
	assertEq(outlineOf("x", 50, 0.0546), nil, "none around a letter")
	for _, size in ipairs({ 50, 80 }) do
		local outline, scale = outlineOf("\\sim", size, 0.0546)
		local stroke = outline :: UIStroke
		assertEq(stroke.Color, color, "color")
		assertTrue(math.abs(stroke.Thickness * scale - size / 100) < 0.001, "thickness at " .. size)
	end
end)

-- The line is a frame of its own, because it can be thicker than its box on screen.
local function checkRule(frame: GuiObject)
	assertEq(frame.ClassName, "Frame", "rule class")
	assertEq(frame.BackgroundTransparency, 1, "nothing behind the line")
	assertEq(#frame:GetChildren(), 1, "one line")
	local line = frame:GetChildren()[1] :: Frame
	assertEq(line.ClassName, "Frame", "line class")
	assertEq(line.Size, UDim2.fromScale(1, 1), "fills its box")
	assertEq(line.AnchorPoint, Vector2.new(0.5, 0.5), "grows from its middle")
	assertEq(line.Position, UDim2.fromScale(0.5, 0.5), "in the middle")
	assertEq(line.BackgroundColor3, color, "fill")
	assertEq(line.BackgroundTransparency, 0, "opacity")
	assertEq(line.BorderSizePixel, 0, "border")
end

runTest("Rule fills the measured thickness with the formula color", function()
	local view = RhoTeX.render(Instance.new("Frame"), "\\frac12", options)
	local rule = childrenOf(view.box)[2]
	local frame = view.root:GetChildren()[2] :: Frame
	assertEq(rule.kind, "Rule", "fraction bar")
	assertEq(frame.Size.Y.Offset, rule.payload.thickness, "thickness")
	checkRule(frame)
end)

local classes: { [string]: string } =
	{ Group = "Frame", Rule = "Frame", Text = "TextLabel", Fallback = "TextLabel", Path = "Frame" }

local function checkPath(box: Box, line: any, path: Path2D)
	assertEq(path.ClassName, "Path2D", "path class")
	assertEq(path.Color3, color, "path color")
	local thickness = MathRenderer.thicknessFor(line.thickness)
	assertTrue(math.abs(path.Thickness - thickness) < 0.001, "path thickness") -- an instance keeps 32 bits of it
	local points = path:GetControlPoints()
	assertEq(#points, #line.points, "point count")
	for i, point in ipairs(line.points) do
		local position = (points[i] :: any).Position
		assertTrue(math.abs(position.X.Scale * box.width - point.x) < 0.01, "x of point " .. i)
		assertTrue(
			math.abs(position.Y.Scale * (box.ascent + box.descent) - point.y) < 0.01,
			"y of point " .. i
		)
	end
end

local function checkTree(box: Box, object: GuiObject)
	checkPlacement(box, object)
	assertEq(object.ClassName, classes[box.kind], box.kind .. " class")
	if box.kind == "Group" then
		assertEq(object.BackgroundTransparency, 1, "group background")
		assertEq(object.BorderSizePixel, 0, "group border")
	end
	local children = object:GetChildren()
	if box.kind == "Path" then
		assertEq(#children, #box.payload.lines, "path count")
		for i, line in ipairs(box.payload.lines) do
			checkPath(box, line, children[i] :: Path2D)
		end
		return
	elseif box.kind == "Rule" then
		checkRule(object)
		return
	end
	local boxes = box.children or {}
	assertEq(#children, #boxes, box.kind .. " child count")
	for i, child in ipairs(boxes) do
		checkTree(child, children[i] :: GuiObject)
	end
end

runTest("every object matches its box in a mixed formula", function()
	local tex =
		"x = \\frac{-b}{2a} + y_i^2 + \\foo{z} + \\sqrt[3]{a} + \\left[\\frac12\\right) + \\Bigl\\{ + \\oint_0^1 \\begin{cases}1 \\\\ 2\\end{cases}"
	local view = RhoTeX.render(Instance.new("Frame"), tex, options)
	checkTree(view.box, view.root)
end)

-- How wide Roblox draws a Path2D of some Thickness on a screen, in pixels. Measured in Studio.
local drawnWidths: { [number]: number } = {
	[1] = 0.98,
	[1.5] = 1.29,
	[2] = 1.5,
	[2.5] = 1.72,
	[3] = 1.98,
	[3.5] = 2.2,
	[3.75] = 2.33,
	[4] = 3.7,
	[4.5] = 4.15,
	[5] = 4.5,
	[6] = 5.26,
	[7] = 5.97,
	[7.75] = 6.6,
	[8] = 7.84,
	[9] = 8.7,
	[10] = 9.57,
}

runTest("a drawn line is as thick as asked, or as close as Roblox gets", function()
	local thicknessFor = MathRenderer.thicknessFor
	assertEq(thicknessFor(0), 0, "nothing")
	for thickness, width in drawnWidths do
		assertTrue(math.abs(thicknessFor(width) - thickness) < 0.001, `{width} pixels need {thickness}`)
	end
	assertEq(thicknessFor(2.6), 3.75, "just above the first gap's lower edge")
	assertEq(thicknessFor(3.4), 4, "just below its upper edge")
	assertEq(thicknessFor(7), 7.75, "second gap, low")
	assertEq(thicknessFor(7.5), 8, "second gap, high")
	local previous = 0
	for width = 0.25, 30, 0.25 do
		local thickness = thicknessFor(width)
		assertTrue(thickness >= previous, "never thinner for a wider line at " .. width)
		previous = thickness
	end
end)

runTest("a drawn line in the world is a pixel wider than asked", function()
	local thicknessFor = MathRenderer.thicknessFor
	assertEq(thicknessFor(4, true), 3, "four pixels need three")
	assertEq(thicknessFor(2.5, true), 1.5, "no gaps")
	assertTrue(thicknessFor(1, true) > 0, "a thickness of 0 draws nothing")
	assertTrue(thicknessFor(1, true) <= 0.1, "one pixel")
end)

-- Only the stand-ins outside Studio let a spec say how large an object is on screen.
if not game:GetService("RunService"):IsStudio() then
	local function resize(object: Instance, width: number, height: number)
		(object :: any):SetAbsoluteSize(Vector2.new(width, height))
	end

	runTest("a rule that is thinner than a pixel on screen is drawn a whole pixel thick", function()
		local view = RhoTeX.render(Instance.new("Frame"), "\\frac12", options)
		local rule = view.root:GetChildren()[2]
		local line = rule:GetChildren()[1] :: Frame
		resize(rule, 40, 0.5)
		assertEq(line.Size, UDim2.fromScale(1, 2), "half a pixel high")
		resize(rule, 0.25, 40)
		assertEq(line.Size, UDim2.fromScale(4, 1), "a quarter of a pixel wide")
		resize(rule, 0, 0)
		assertEq(line.Size, UDim2.fromScale(4, 1), "not on screen")
		resize(rule, 40, 3)
		assertEq(line.Size, UDim2.fromScale(1, 1), "thick enough")
		line.Parent = nil
		resize(rule, 40, 0.5)
		assertEq(line.Size, UDim2.fromScale(1, 1), "taken out of its frame")
	end)

	runTest(
		"a drawn line follows its size on screen down to one pixel, in the world and out of it",
		function()
			for _, case in
				{
					{ Instance.new("ScreenGui"), 5, 1.032 },
					{ Instance.new("SurfaceGui"), 3.5, 0.05 },
					{ Instance.new("BillboardGui"), 3.5, 0.05 },
				} :: { { any } }
			do
				local view = RhoTeX.render(case[1], "\\sqrt{x}", options)
				local sign = childrenOf(view.box)[1]
				local frame = view.root:GetChildren()[1]
				local paths = frame:GetChildren() :: { any }
				assertEq(#paths, 2, "lines of a root")
				for i, path in paths do
					local function checkThickness(pixels: number, thickness: number)
						local scale = pixels / sign.payload.lines[i].thickness
						resize(frame, sign.width * scale, (sign.ascent + sign.descent) * scale)
						local label = `line {i}, {pixels} pixels in a {case[1].ClassName}`
						assertTrue(
							math.abs(path.Thickness - thickness) < 0.001,
							label .. ": " .. path.Thickness
						)
					end
					checkThickness(0.2, case[3])
					checkThickness(4.5, case[2])
					resize(frame, 0, 0)
					assertTrue(math.abs(path.Thickness - case[2]) < 0.001, "not on screen")
				end
			end
		end
	)

	-- Roblox keeps a connected function as long as its object lives. A function that refers to this object itself keeps
	-- it alive in turn, and a formula that nobody destroys stays in memory. The stand-ins keep every connected function,
	-- so whatever one refers to is still here after the garbage is gone.
	runTest("a line that follows the size of its frame doesn't keep the frame in memory", function()
		local bar = childrenOf(RhoTeX.render(Instance.new("Frame"), "\\frac12", options).box)[2]
		local sign = childrenOf(RhoTeX.render(Instance.new("Frame"), "\\sqrt{x}", options).box)[1]

		local made = setmetatable({}, { __mode = "k" }) :: any
		local library = Instance :: any
		local create = library.new
		library.new = function(class: string): Instance
			local object = create(class)
			made[object] = true
			return object
		end
		for _, box in { bar, sign } do
			MathRenderer.render(box, Color3.new(0, 0, 0))
		end
		library.new = create

		-- Twice, because the first round may have begun before the frames were dropped.
		for _ = 1, 2 do
			local control = setmetatable({ {} } :: { any }, { __mode = "v" }) :: any
			while control[1] do
				local _garbage = table.create(1000, 0)
			end
		end
		local kept = 0
		for object in made do
			kept += 1
			assertTrue(object.Parent ~= nil, `a {object.ClassName} without a parent is still there`)
		end
		assertTrue(kept > 0, "the lines themselves, or this test sees nothing")
	end)
end

-- At size 64, lines are 2 pixels thick on a screen and 4 on a board.
runTest("a formula on a board gets thicker lines, unless the caller chose them", function()
	local surface = Instance.new("SurfaceGui")
	local inside = Instance.new("Frame")
	inside.Parent = surface
	local plain: RhoTeX.RenderOptions = { measureText = fakeMeasure, fontSize = 64 }
	local chosen = table.clone(plain)
	chosen.lineThickness = 0.1
	local notANumber, infinite, negative = table.clone(plain), table.clone(plain), table.clone(plain)
	notANumber.lineThickness = 0 / 0
	infinite.lineThickness = math.huge
	negative.lineThickness = -math.huge
	local thinnest = table.clone(plain)
	thinnest.lineThickness = 0
	table.freeze(plain)
	for _, case in
		{
			{ surface, plain, 4 },
			{ inside, plain, 4 },
			{ inside, chosen, 6 },
			{ inside, notANumber, 4 },
			{ inside, infinite, 4 },
			{ inside, negative, 4 },
			{ inside, thinnest, 1 },
			{ Instance.new("ScreenGui"), plain, 2 },
			{ Instance.new("BillboardGui"), plain, 2 },
			{ Instance.new("Frame"), plain, 2 },
		} :: { { any } }
	do
		local view = RhoTeX.render(case[1], "\\frac{a}{b}", case[2])
		assertEq(childrenOf(view.box)[2].payload.thickness, case[3], `bar in a {case[1].ClassName}`)
		local sign = childrenOf(RhoTeX.render(case[1], "=", case[2]).box)[1]
		assertEq(sign.payload.stroke ~= nil, case[3] > 2, `thicker sign in a {case[1].ClassName}`)
	end
	local black = Color3.new(0, 0, 0)
	assertEq(RhoTeX.render(surface, "x").box.payload.fontSize, 24, "no options at all")
	assertEq((RhoTeX.render(surface, "x").root :: TextLabel).TextColor3, black, "and the usual color")
end)

runTest("a board keeps the size that a registered Fallback handler gives", function()
	withRegistration("Fallback", function()
		RhoTeX.registerRenderer("Fallback", function()
			return Instance.new("Frame")
		end, function()
			return { width = 42, ascent = 21, descent = 4 }
		end)
		local view = RhoTeX.render(
			Instance.new("SurfaceGui"),
			"\\frac{\\foo}{a}",
			{ measureText = fakeMeasure, fontSize = 64 }
		)
		assertEq(childrenOf(view.box)[1].width, 42, "its size")
		assertEq(childrenOf(view.box)[2].payload.thickness, 4, "thicker bar")
	end)
end)

runTest("text tags remain literal", function()
	local view = RhoTeX.render(Instance.new("Frame"), "\\text{<b>hi</b>}", options)
	local label = view.root :: TextLabel
	assertEq(label.Text, "<b>hi</b>", "tags")
	assertEq(label.RichText, false, "plain text")
end)

runTest("fontSize reaches layout and the label", function()
	local view = RhoTeX.render(Instance.new("Frame"), "x", { measureText = fakeMeasure, fontSize = 37 })
	assertEq(view.box.payload.fontSize, 37, "layout size")
	assertEq((view.root :: TextLabel).TextSize, 37, "label size")
end)

runTest("color defaults to black", function()
	local view = RhoTeX.render(Instance.new("Frame"), "x", { measureText = fakeMeasure })
	assertEq((view.root :: TextLabel).TextColor3, Color3.new(0, 0, 0), "default color")
end)

runTest("maxDepth limits parsing", function()
	local view = RhoTeX.render(Instance.new("Frame"), "{{x}}", { measureText = fakeMeasure, maxDepth = 1 })
	assertTrue(#view.errors > 0, "depth limit ignored")
end)

runTest("maxTokens limits parsing", function()
	local view = RhoTeX.render(Instance.new("Frame"), "x+y", { measureText = fakeMeasure, maxTokens = 1 })
	assertTrue(#view.errors > 0, "token limit ignored")
	assertEq((view.root :: TextLabel).Text, "x", "parsed prefix")
end)

runTest("broken TeX mounts the readable part and reports the parser errors", function()
	local container = Instance.new("Frame")
	local tex = "x\\"
	local view = RhoTeX.render(container, tex, options)
	assertEq(view.root.Parent, container, "mounted root")
	assertEq((view.root :: TextLabel).Text, "x", "readable part")
	assertTrue(#view.errors > 0, "missing parse error")
	assertEq(table.concat(view.errors), table.concat(MathParser.parse(tex).errors), "parser errors")
end)

runTest("good TeX has no errors", function()
	local view = RhoTeX.render(Instance.new("Frame"), "x+y", options)
	assertEq(#view.errors, 0, "error count")
end)

local function image(): GuiObject
	local object = Instance.new("ImageLabel")
	object.Position = UDim2.fromScale(1, 1)
	object.Size = UDim2.fromScale(1, 1)
	return object
end

local metrics = { width = 61, ascent = 7, descent = 11 }
local function measure(): MathLayout.FallbackMetrics
	return metrics
end

local raw = "\\foo{a\n b}"

runTest("registered measurement works with reused frozen options", function()
	withRegistration("Fallback", function()
		local frozen: RhoTeX.RenderOptions = { measureText = fakeMeasure }
		table.freeze(frozen)
		RhoTeX.registerRenderer("Fallback", image, measure)
		local container = Instance.new("Frame")
		assertEq(RhoTeX.render(container, raw, frozen).box.width, metrics.width, "registered width")
		RhoTeX.render(container, "x", frozen)
		assertEq(frozen.measureFallback, nil, "no injected measure")
		assertEq(frozen.measureText, fakeMeasure, "original measureText")
	end)
end)

runTest("custom Fallback receives raw TeX and aligns the measured image with its neighbours", function()
	withRegistration("Fallback", function()
		local seen: Box? = nil
		RhoTeX.registerRenderer("Fallback", function(box: Box, context: RhoTeX.RenderContext)
			seen = box
			assertEq(box.payload.rawTex, raw, "handler source")
			assertEq(context.color, color, "context color")
			return image()
		end, function(tex: string, _size: number)
			assertEq(tex, raw, "measurement source")
			return metrics
		end)
		local view = RhoTeX.render(Instance.new("Frame"), "x" .. raw .. "y", options)
		local boxes = childrenOf(view.box)
		local box = boxes[2]
		assertEq(seen, box, "handler box")
		assertEq(box.width, metrics.width, "width")
		assertEq(box.ascent, metrics.ascent, "ascent")
		assertEq(box.descent, metrics.descent, "descent")
		local objects = view.root:GetChildren()
		assertEq(objects[2].ClassName, "ImageLabel", "image")
		for i, child in ipairs(boxes) do
			local object = objects[i] :: GuiObject
			checkPlacement(child, object)
			assertEq(object.Position.Y.Offset + child.ascent, view.box.ascent, "shared baseline")
		end
	end)
end)

runTest("custom Fallback receives the source of each command that is not supported", function()
	withRegistration("Fallback", function()
		local sources: { string } = {}
		RhoTeX.registerRenderer("Fallback", function(box: Box)
			table.insert(sources, box.payload.rawTex)
			return image()
		end, measure)
		RhoTeX.render(Instance.new("Frame"), "\\overline{x} + \\left(\\widehat{y}\\right)", options)
		assertEq(table.concat(sources, " and "), "\\overline{x} and \\widehat{y}", "sources")
	end)
end)

-- Draws an x and a command that isn't supported. The font of the x has to load first, and `change` runs meanwhile.
local function checkChangeWhileLoading(changing: RhoTeX.RenderOptions, change: () -> ())
	changing.color = color
	changing.measureText = function(text: string, font: MathLayout.FontSpec, size: number)
		coroutine.yield()
		return fakeMeasure(text, font, size)
	end
	local container = Instance.new("Frame")
	local rendering = coroutine.create(function()
		RhoTeX.render(container, "x" .. raw, changing)
	end)
	assertTrue(coroutine.resume(rendering), "start")
	assertEq(coroutine.status(rendering), "suspended", "status while the font loads")
	changing.color = Color3.new(1, 1, 1)
	change()
	while coroutine.status(rendering) == "suspended" do
		assertTrue(coroutine.resume(rendering), "finish")
	end

	local objects = container:GetChildren()[1]:GetChildren()
	assertEq((objects[1] :: TextLabel).TextColor3, color, "color")
	assertEq(objects[2].ClassName, "ImageLabel", "drawn by the renderer that it was measured for")
	local size = UDim2.fromOffset(metrics.width, metrics.ascent + metrics.descent)
	assertEq((objects[2] :: GuiObject).Size, size, "measured for that renderer")
end

runTest("a renderer that is replaced while a font loads still draws this formula", function()
	withRegistration("Fallback", function()
		RhoTeX.registerRenderer("Fallback", image, measure)
		checkChangeWhileLoading({}, function()
			RhoTeX.registerRenderer("Fallback", nil)
		end)
	end)
end)

runTest("options that change while a font loads only reach later formulas", function()
	local renderers: RhoTeX.Renderers = { Fallback = image }
	local changing: RhoTeX.RenderOptions = { renderers = renderers, measureFallback = measure }
	checkChangeWhileLoading(changing, function()
		renderers.Fallback = nil
		changing.renderers = {
			Fallback = function()
				return Instance.new("Frame")
			end,
		}
		changing.measureFallback = nil
	end)
end)

runTest("per-call measurement overrides the registered measurement for that call only", function()
	withRegistration("Fallback", function()
		RhoTeX.registerRenderer("Fallback", image, measure)
		local container = Instance.new("Frame")
		local view = RhoTeX.render(container, raw, {
			measureText = fakeMeasure,
			measureFallback = function()
				return { width = 42, ascent = 21, descent = 4 }
			end,
		})
		assertEq(view.box.width, 42, "local width")
		assertEq(RhoTeX.render(container, raw, options).box.width, metrics.width, "registered width")
	end)
end)

local function checkTextSize(box: Box)
	local expected = MathLayout.layout(MathParser.parse(raw).ast, options)
	assertEq(box.width, expected.width, "text width")
	assertEq(box.ascent, expected.ascent, "text ascent")
	assertEq(box.descent, expected.descent, "text descent")
end

runTest("replacing Fallback without a measure restores text metrics", function()
	withRegistration("Fallback", function()
		RhoTeX.registerRenderer("Fallback", image, measure)
		RhoTeX.registerRenderer("Fallback", image)
		local view = RhoTeX.render(Instance.new("Frame"), raw, options)
		checkTextSize(view.box)
		assertEq(view.root.ClassName, "ImageLabel", "replacement")
	end)
end)

runTest("resetting Fallback restores label and text metrics only for later views", function()
	withRegistration("Fallback", function()
		local container = Instance.new("Frame")
		RhoTeX.registerRenderer("Fallback", image, measure)
		local first = RhoTeX.render(container, raw, options)
		RhoTeX.registerRenderer("Fallback", nil)
		local nextView = RhoTeX.render(container, raw, options)
		checkLabel(nextView.box, nextView.root)
		checkTextSize(nextView.box)
		checkPlacement(nextView.box, nextView.root)
		assertEq(first.root.Parent, container, "original still mounted")
		assertEq(first.root.ClassName, "ImageLabel", "original image")
		checkPlacement(first.box, first.root)
	end)
end)

runTest("a nil Fallback handler discards even a supplied measure", function()
	withRegistration("Fallback", function()
		RhoTeX.registerRenderer("Fallback", nil, measure)
		local view = RhoTeX.render(Instance.new("Frame"), raw, options)
		checkTextSize(view.box)
		checkLabel(view.box, view.root)
	end)
end)

local function button(): GuiObject
	return Instance.new("TextButton")
end

runTest("renderers: handlers for one formula leave the registered ones alone", function()
	withRegistration("Rule", function()
		local container = Instance.new("Frame")
		RhoTeX.registerRenderer("Rule", image)
		local own: RhoTeX.RenderOptions = { measureText = fakeMeasure, renderers = { Rule = button } }
		table.freeze(own)
		for _, case in ipairs({ { own, "TextButton" }, { options, "ImageLabel" } } :: { { any } }) do
			local objects = RhoTeX.render(container, "\\frac{a}{b}", case[1]).root:GetChildren()
			assertEq(objects[2].ClassName, case[2], "bar")
			assertEq(objects[1].ClassName, "TextLabel", "other kinds")
		end
	end)
end)

runTest("renderers: a formula drawn while another one waits for its font isn't affected", function()
	local container = Instance.new("Frame")
	local rendering = coroutine.create(function()
		RhoTeX.render(container, "x", {
			measureText = function(text: string, font: MathLayout.FontSpec, size: number)
				coroutine.yield()
				return fakeMeasure(text, font, size)
			end,
			renderers = { Text = image },
		})
	end)
	assertTrue(coroutine.resume(rendering), "start")
	local other = RhoTeX.render(container, "y", options)
	assertTrue(coroutine.resume(rendering), "finish")
	assertEq(other.root.ClassName, "TextLabel", "other formula")
	assertEq(container:GetChildren()[2].ClassName, "ImageLabel", "waiting formula")
end)

runTest("renderers: a Fallback handler doesn't get the size of the registered one", function()
	withRegistration("Fallback", function()
		RhoTeX.registerRenderer("Fallback", image, measure)
		local own: RhoTeX.RenderOptions = { measureText = fakeMeasure, renderers = { Fallback = button } }
		local view = RhoTeX.render(Instance.new("Frame"), raw, own)
		assertEq(view.root.ClassName, "TextButton", "its drawing")
		checkTextSize(view.box)
		own.measureFallback = function()
			return { width = 42, ascent = 21, descent = 4 }
		end
		assertEq(RhoTeX.render(Instance.new("Frame"), raw, own).box.width, 42, "its own size")
	end)
end)

runTest("render needs no options", function()
	local container = Instance.new("Frame")
	local view = RhoTeX.render(container, "x+\\frac12")
	assertEq(view.root.Parent, container, "mounted root")
	assertEq(#view.errors, 0, "error count")
	assertTrue(view.box.width > 0, "no width")
end)

runTest("render without options draws in black, and broken TeX still mounts", function()
	local letter = RhoTeX.render(Instance.new("Frame"), "x")
	assertEq((letter.root :: TextLabel).TextColor3, Color3.new(0, 0, 0), "color")
	local container = Instance.new("Frame")
	local broken = RhoTeX.render(container, "\\frac{a")
	assertEq(broken.root.Parent, container, "mounted root")
	assertTrue(#broken.errors > 0, "missing parse error")
end)

-- Everything in a box and the boxes inside it, to compare two layouts.
local function describe(value: any): string
	if type(value) ~= "table" then
		return tostring(value)
	end
	local parts = {}
	for key, item in pairs(value) do
		table.insert(parts, `{key}={describe(item)}`)
	end
	table.sort(parts)
	return "(" .. table.concat(parts, " ") .. ")"
end

runTest("layout gives the box and the errors that render gives", function()
	local formulas = {
		"x+y",
		"\\frac{a}{b^2}",
		"\\sqrt[3]{x}",
		"\\left( \\sum_{k=1}^n k \\right)",
		"\\begin{pmatrix} 1 & 2 \\\\ 3 & 4 \\end{pmatrix}",
		raw,
		"x\\",
		"\\begin{pmatrix} a",
		"",
	}
	for _, tex in formulas do
		local view = RhoTeX.render(Instance.new("Frame"), tex, options)
		local result = RhoTeX.layout(tex, options)
		assertEq(describe(result.box), describe(view.box), "boxes of " .. tex)
		assertEq(table.concat(result.errors, "; "), table.concat(view.errors, "; "), "errors of " .. tex)
	end
	assertTrue(RhoTeX.layout("x+\\frac12").box.width > 0, "no width without options")
end)

-- layout has no container to look at. The number is the one docs/configuration.md gives for a SurfaceGui.
runTest("layout gives the box of a formula on a board when told the board's line thickness", function()
	local tex = "\\sqrt{\\frac{a}{b}}="
	local plain: RhoTeX.RenderOptions = { measureText = fakeMeasure, fontSize = 64 }
	local thick = table.clone(plain)
	thick.lineThickness = 0.06
	local onBoard = describe(RhoTeX.render(Instance.new("SurfaceGui"), tex, plain).box)
	assertEq(describe(RhoTeX.layout(tex, thick).box), onBoard, "boxes on a board")
	assertTrue(describe(RhoTeX.layout(tex, plain).box) ~= onBoard, "a board's box is the screen's")
end)

runTest("layout draws nothing", function()
	local function drawn(): GuiObject
		error("a handler ran")
	end
	local box = RhoTeX.layout("x+\\frac{a}{b}+\\foo", {
		measureText = fakeMeasure,
		renderers = { Text = drawn, Rule = drawn, Group = drawn, Fallback = drawn },
	}).box
	assertEq(box.kind, "Group", "kind")
end)

local function hasFallback(box: Box): boolean
	if box.kind == "Fallback" then
		return true
	end
	for _, child in ipairs(box.children or {}) do
		if hasFallback(child) then
			return true
		end
	end
	return false
end

-- The list under "Not supported yet" in docs/latex-support.md. When RhoTeX learns to draw one of these, this test
-- fails: take the command out of both lists.
runTest("what the docs list as not supported yet is drawn as its source, and is no error", function()
	local listed = {
		"\\hat{x}",
		"\\vec{v}",
		"\\bar{x}",
		"\\overline{AB}",
		"\\dot{x}",
		"\\tilde{x}",
		"\\underbrace{a+b}",
		"\\mathbf{v}",
		"\\mathbb{R}",
		"\\mathcal{L}",
		"\\mathit{x}",
		"\\mathsf{x}",
		"\\textbf{bold}",
		"\\color{red} x",
		"\\textcolor{red}{x}",
		"\\overset{a}{=}",
		"\\stackrel{a}{=}",
		"\\substack{a \\\\ b}",
		"\\begin{aligned} a &= b \\end{aligned}",
		"\\begin{align} a &= b \\end{align}",
		"\\begin{array}{cc} a & b \\end{array}",
		"\\boxed{x}",
		"\\cancel{x}",
		"\\phantom{x}",
		"x \\mapsto y",
		"a \\longrightarrow b",
		"a \\oplus b",
		"a \\otimes b",
		"a \\star b",
		"a^\\dagger",
		"a \\not= b",
		"a \\pmod{n}",
		"\\ce{H2O}",
	}
	for _, tex in listed do
		local result = RhoTeX.layout(tex, options)
		assertEq(table.concat(result.errors, "; "), "", "errors of " .. tex)
		assertTrue(hasFallback(result.box), "no Fallback in " .. tex)
	end
end)

runTest("layout sizes a Fallback by the rule that render follows", function()
	withRegistration("Fallback", function()
		RhoTeX.registerRenderer("Fallback", image, measure)
		assertEq(RhoTeX.layout(raw, options).box.width, metrics.width, "registered measure")

		local own: RhoTeX.RenderOptions = { measureText = fakeMeasure, renderers = { Fallback = image } }
		local ownWidth = RhoTeX.render(Instance.new("Frame"), raw, own).box.width
		assertTrue(ownWidth ~= metrics.width, "registered measure used for another handler")
		assertEq(RhoTeX.layout(raw, own).box.width, ownWidth, "handler of the call")

		local sized: RhoTeX.RenderOptions = {
			measureText = fakeMeasure,
			measureFallback = function()
				return { width = 42, ascent = 21, descent = 4 }
			end,
		}
		assertEq(RhoTeX.layout(raw, sized).box.width, 42, "measure of the call")
	end)
	assertTrue(RhoTeX.layout(raw, options).box.width ~= metrics.width, "measure kept after the reset")
end)

runTest("resolveFontFace gives the font that was measured", function()
	assertEq(RhoTeX.resolveFontFace, MathLayout.resolveFontFace, "same function")
	local box = RhoTeX.layout("x", options).box
	assertEq(
		RhoTeX.resolveFontFace(box.payload.font),
		MathLayout.resolveFontFace(box.payload.font),
		"font of x"
	)
end)

local function makeBox(kind: string): Box
	-- Layout's BoxKind union only lists the built-in kinds.
	return { kind = kind :: any, x = 3, y = 5, width = 12, ascent = 8, descent = 4, payload = {} }
end

runTest("a new kind can be drawn unparented and removed", function()
	local box = makeBox("Diagram")
	MathRenderer.register("Diagram", image)
	local object = MathRenderer.render(box, color)
	assertEq(object.ClassName, "ImageLabel", "registered class")
	assertEq(object.Parent, nil, "detached root")
	checkPlacement(box, object)
	MathRenderer.register("Diagram", nil)
	expectError(function()
		MathRenderer.render(box, color)
	end, "Diagram")
end)

runTest("a misspelled kind is refused, and the error points to the line that used it", function()
	local container = Instance.new("Frame")
	local calls: { () -> () } = {
		function()
			RhoTeX.registerRenderer("text", image)
		end,
		function()
			RhoTeX.registerRenderer("text", nil)
		end,
		function()
			RhoTeX.render(container, "x", { measureText = fakeMeasure, renderers = { text = image } :: any })
		end,
	}
	for _, call in calls do
		expectError(call, 'Unknown box kind "text"')
		expectError(call, "MathRenderer.spec")
	end
	assertEq(#container:GetChildren(), 0, "formulas drawn")
	assertEq(MathRenderer.getHandlers().text, nil, "registered")
end)

runTest("only the five kinds that layout makes can be registered", function()
	for _, kind in { "Text", "Rule", "Path", "Group", "Fallback" } do
		RhoTeX.registerRenderer(kind, image)
		RhoTeX.registerRenderer(kind, nil)
	end
	for _, kind in { "SliceGlyph", "Diagram", "" } do
		expectError(function()
			RhoTeX.registerRenderer(kind, image)
		end, "Unknown box kind")
		assertEq(MathRenderer.getHandlers()[kind], nil, "registered " .. kind)
	end
end)

runTest("the table of handlers can only be replaced, not changed", function()
	assertTrue(table.isfrozen(MathRenderer.getHandlers()), "before registering")
	withRegistration("Rule", function()
		local before = MathRenderer.getHandlers()
		RhoTeX.registerRenderer("Rule", image)
		assertTrue(table.isfrozen(MathRenderer.getHandlers()), "after registering")
		assertTrue(before.Rule ~= image and MathRenderer.getHandlers().Rule == image, "a new table")
	end)
end)

local function checkHandlerError(kind: string, handler: RhoTeX.RenderHandler, fragment: string)
	withRegistration(kind, function()
		local container = Instance.new("Frame")
		RhoTeX.registerRenderer(kind, handler)
		expectError(function()
			RhoTeX.render(container, "x" .. raw, options)
		end, fragment)
		assertEq(#container:GetChildren(), 0, "container must stay empty")
	end)
end

runTest("returning nil leaves a box to the built-in renderer and its text size", function()
	withRegistration("Fallback", function()
		RhoTeX.registerRenderer("Fallback", function(box: Box)
			return if box.payload.rawTex == "\\mine" then image() else nil
		end, function(tex: string)
			return if tex == "\\mine" then metrics else nil
		end)
		local view = RhoTeX.render(Instance.new("Frame"), "\\mine" .. raw, options)
		local boxes, objects = childrenOf(view.box), view.root:GetChildren()
		assertEq(objects[1].ClassName, "ImageLabel", "handled box")
		assertEq(boxes[1].width, metrics.width, "handled width")
		checkLabel(boxes[2], objects[2] :: GuiObject)
		checkTextSize(boxes[2])
		checkPlacement(boxes[2], objects[2] :: GuiObject)
	end)
end)

runTest("returning nil gives every kind its own built-in drawing", function()
	for kind in pairs(classes) do
		withRegistration(kind, function()
			RhoTeX.registerRenderer(kind, function()
				return nil
			end)
			local tex = "x + \\frac{a}{b} + \\foo + \\sqrt{x}"
			local view = RhoTeX.render(Instance.new("Frame"), tex, options)
			checkTree(view.box, view.root)
		end)
	end
end)

runTest("returning nil for a kind without a built-in renderer names the kind", function()
	MathRenderer.register("Diagram", function()
		return nil
	end)
	expectError(function()
		MathRenderer.render(makeBox("Diagram"), color)
	end, "Diagram")
	MathRenderer.register("Diagram", nil)
end)

runTest("a non-GuiObject instance is rejected before mounting", function()
	checkHandlerError(
		"Fallback",
		function()
			return Instance.new("Folder")
		end :: any,
		"Fallback"
	)
end)

runTest("a handler error reaches the caller without mounting a partial formula", function()
	checkHandlerError("Fallback", function()
		error("image unavailable")
	end, "image unavailable")
end)

runTest("a kind without a handler names the kind and mounts nothing", function()
	checkHandlerError("Group", function(_box: Box, context: RhoTeX.RenderContext)
		return context.renderBox(makeBox("Sticker"))
	end, "Sticker")
end)

runTest("only Fallback accepts a measure", function()
	withRegistration("Text", function()
		expectError(function()
			RhoTeX.registerRenderer("Text", image, measure)
		end, "Fallback")
	end)
end)

runTest("unmount destroys just this formula and is safe twice", function()
	local container = Instance.new("Frame")
	local sibling = Instance.new("Frame")
	sibling.Parent = container
	local view = RhoTeX.render(container, "x+y", options)
	local child = view.root:GetChildren()[1]
	view:unmount()
	view:unmount()
	assertEq(#container:GetChildren(), 1, "remaining child count")
	assertEq(sibling.Parent, container, "sibling preserved")
	assertEq(child.Parent, nil, "formula descendants destroyed")
end)

print(string.format("MathRenderer.spec: %d passed, %d failed", passed, failed))
for _, msg in ipairs(failures) do
	warn(msg)
end

return {
	passed = passed,
	failed = failed,
	failures = failures,
}
