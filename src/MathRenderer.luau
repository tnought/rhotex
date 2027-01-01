--!strict
-- Layer 3: BoxTree -> GuiObjects, through one replaceable handler per kind of box.

local MathLayout = require("./MathLayout")
local MathShapes = require("./MathShapes")

type Box = MathLayout.Box

export type RenderContext = {
	color: Color3,
	renderBox: (box: Box) -> GuiObject, -- draws a child box, already placed and sized
}

-- Decides what an object looks like. Its position and size are set afterwards, from the box.
-- Returning nil leaves the box to the built-in handler.
export type RenderHandler = (box: Box, context: RenderContext) -> GuiObject?
export type RendererRegistry = { [string]: RenderHandler }

local MAX_TEXT_SIZE = 100 -- Roblox draws no larger text

local function transparentFrame(): Frame
	local frame = Instance.new("Frame")
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	return frame
end

local function renderText(box: Box, context: RenderContext): GuiObject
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
	-- Otherwise Roblox collects individual glyphs for translation.
	label.AutoLocalize = false
	if payload.stroke then
		local stroke = Instance.new("UIStroke")
		stroke.Color = context.color
		stroke.Thickness = payload.stroke
		stroke.Parent = label
	end
	return label
end

-- The size on screen of the frame that holds `line`. For the functions below, which run when that size changes: Roblox
-- keeps them as long as the frame lives, so if they referred to the frame itself, each would keep the other, and a
-- formula that nobody destroys would stay in memory.
local function sizeOfFrameAround(line: Instance): Vector2
	local frame = line.Parent
	return if frame and frame:IsA("GuiObject") then frame.AbsoluteSize else Vector2.zero
end

-- Under a UIScale, a line can get thinner than a pixel. Roblox then leaves it out wherever it covers no pixel's middle,
-- so it's drawn a whole pixel thick instead.
local function renderRule(_box: Box, context: RenderContext): GuiObject
	local frame = transparentFrame()
	local line = Instance.new("Frame")
	line.AnchorPoint = Vector2.new(0.5, 0.5)
	line.Position = UDim2.fromScale(0.5, 0.5)
	line.Size = UDim2.fromScale(1, 1)
	line.BackgroundColor3 = context.color
	line.BackgroundTransparency = 0
	line.BorderSizePixel = 0
	line.Parent = frame

	frame:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		local drawn = sizeOfFrameAround(line)
		if drawn.X > 0 and drawn.Y > 0 then
			line.Size = UDim2.fromScale(math.max(1, 1 / drawn.X), math.max(1, 1 / drawn.Y))
		end
	end)
	return frame
end

local function renderGroup(box: Box, context: RenderContext): GuiObject
	local frame = transparentFrame()
	if box.children then
		for _, child in ipairs(box.children) do
			context.renderBox(child).Parent = frame
		end
	end
	return frame
end

-- On a screen, Roblox draws a Path2D thinner than its Thickness, and can't draw every width: nothing between 2.3 and
-- 3.7 pixels, or between 6.6 and 7.8. Measured in Studio on a Mac; a simulated PC and phone gave the same.
local ASKED = { 0, 1, 1.5, 2, 2.5, 3, 3.5, 3.75, 4, 4.5, 5, 6, 7, 7.75, 8, 9, 10 }
local DRAWN = { 0, 0.98, 1.29, 1.5, 1.72, 1.98, 2.2, 2.33, 3.7, 4.15, 4.5, 5.26, 5.97, 6.6, 7.84, 8.7, 9.57 }

-- The Thickness that comes out closest to `width` pixels, so that a drawn line matches the rules beside it. In the
-- world, on a SurfaceGui or BillboardGui, every line comes out one pixel wider than its Thickness.
local function thicknessFor(width: number, inWorld: boolean?): number
	if inWorld then
		return math.max(0.05, width - 1) -- 0 would draw nothing
	end
	for i = 2, #DRAWN do
		if width <= DRAWN[i] then
			local share = (width - DRAWN[i - 1]) / (DRAWN[i] - DRAWN[i - 1])
			if ASKED[i] == 4 or ASKED[i] == 8 then
				share = math.round(share) -- the two gaps
			end
			return ASKED[i - 1] + (ASKED[i] - ASKED[i - 1]) * share
		end
	end
	return width * 1.045
end

local function isInWorld(object: Instance): boolean
	local gui = object:FindFirstAncestorWhichIsA("LayerCollector")
	return gui ~= nil and (gui:IsA("SurfaceGuiBase") or gui:IsA("BillboardGui"))
end

-- Points and handles are shares of the frame, so they follow a UIScale by themselves. The thickness doesn't.
local function renderPath(box: Box, context: RenderContext): GuiObject
	local width, height = box.width, box.ascent + box.descent
	local lines: { MathShapes.Line } = box.payload.lines
	local frame = transparentFrame()

	local paths: { Path2D } = {}
	for i, line in ipairs(lines) do
		local points: { Path2DControlPoint } = {}
		for j, point in ipairs(line.points) do
			points[j] = Path2DControlPoint.new(
				UDim2.fromScale(point.x / width, point.y / height),
				UDim2.fromScale(point.inX / width, point.inY / height),
				UDim2.fromScale(point.outX / width, point.outY / height)
			)
		end
		local path = Instance.new("Path2D")
		path.Color3 = context.color
		path.Thickness = thicknessFor(line.thickness)
		path:SetControlPoints(points)
		path.Parent = frame
		paths[i] = path
	end

	frame:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		for i, path in ipairs(paths) do
			local drawnHeight = sizeOfFrameAround(path).Y
			if drawnHeight > 0 then
				local pixels = math.max(1, lines[i].thickness * drawnHeight / height) -- at least one, like a rule
				path.Thickness = thicknessFor(pixels, isInWorld(path))
			end
		end
	end)
	return frame
end

local builtins: RendererRegistry = {
	Text = renderText,
	Fallback = renderText,
	Rule = renderRule,
	Path = renderPath,
	Group = renderGroup,
}
table.freeze(builtins)
-- Never changed, only replaced: a formula that is being drawn keeps the handlers it started with.
local currentHandlers = builtins
local MathRenderer = {}

-- For the spec, which can't see how thick a line really comes out.
MathRenderer.thicknessFor = thicknessFor

-- Replaces the handler for a kind of box. nil puts the built-in one back.
function MathRenderer.register(kind: string, handler: RenderHandler?)
	local handlers = table.clone(currentHandlers)
	handlers[kind] = handler or builtins[kind]
	currentHandlers = table.freeze(handlers)
end

function MathRenderer.getHandlers(): RendererRegistry
	return currentHandlers
end

-- A sign larger than Roblox draws text. Its handler draws it as large as it can be, and a UIScale enlarges that. The
-- UIScale has a frame of its own, because what the handler returns may have one too.
local function renderLargeText(box: Box, renderBox: (box: Box) -> GuiObject): GuiObject
	local scale = box.payload.fontSize / MAX_TEXT_SIZE
	local smaller = table.clone(box)
	smaller.x, smaller.y = 0, 0
	smaller.width = math.round(box.width / scale)
	smaller.ascent, smaller.descent = math.round(box.ascent / scale), math.round(box.descent / scale)
	smaller.payload = table.clone(box.payload)
	smaller.payload.fontSize = MAX_TEXT_SIZE
	smaller.payload.stroke = if box.payload.stroke then box.payload.stroke / scale else nil

	local enlarged = transparentFrame()
	enlarged.Size = UDim2.fromScale(1 / scale, 1 / scale)
	local uiScale = Instance.new("UIScale")
	uiScale.Scale = scale
	uiScale.Parent = enlarged
	renderBox(smaller).Parent = enlarged

	local frame = transparentFrame()
	enlarged.Parent = frame
	return frame
end

-- Draws a box tree and returns its root, without a parent. The current handlers are used if none are given.
function MathRenderer.render(box: Box, color: Color3, registry: RendererRegistry?): GuiObject
	local handlers = registry or currentHandlers
	local context: RenderContext
	local function renderBox(child: Box): GuiObject
		local handler = handlers[child.kind]
		if not handler then
			error(`No renderer registered for {child.kind}`)
		end
		local object: GuiObject?
		if child.kind == "Text" and child.payload.fontSize > MAX_TEXT_SIZE then
			object = renderLargeText(child, context.renderBox)
		else
			object = handler(child, context)
		end
		if object == nil and builtins[child.kind] then
			object = builtins[child.kind](child, context)
		end
		if typeof(object) ~= "Instance" or not object:IsA("GuiObject") then
			error(`Renderer for {child.kind} must return a GuiObject`)
		end
		object.Position = UDim2.fromOffset(child.x, child.y)
		object.Size = UDim2.fromOffset(child.width, child.ascent + child.descent)
		return object
	end

	context = { color = color, renderBox = renderBox }
	return renderBox(box)
end

return MathRenderer
