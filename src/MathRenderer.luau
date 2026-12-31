--!strict
-- ReplicatedStorage/RhoTeX/MathRenderer.luau
-- Layer 3: BoxTree -> GuiObjects, through one replaceable handler per kind of box.

local MathLayout = require("./MathLayout")

type Box = MathLayout.Box

export type RenderContext = {
	color: Color3,
	renderBox: (box: Box) -> GuiObject, -- draws a child box, already placed and sized
}

-- Decides what an object looks like. Its position and size are set afterwards, from the box.
-- Returning nil leaves the box to the built-in handler.
export type RenderHandler = (box: Box, context: RenderContext) -> GuiObject?
export type RendererRegistry = { [string]: RenderHandler }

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
	return label
end

local function renderRule(_box: Box, context: RenderContext): GuiObject
	local frame = Instance.new("Frame")
	frame.BackgroundColor3 = context.color
	frame.BackgroundTransparency = 0
	frame.BorderSizePixel = 0
	return frame
end

local function renderGroup(box: Box, context: RenderContext): GuiObject
	local frame = Instance.new("Frame")
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	if box.children then
		for _, child in ipairs(box.children) do
			context.renderBox(child).Parent = frame
		end
	end
	return frame
end

local builtins: RendererRegistry = {
	Text = renderText,
	Fallback = renderText,
	Rule = renderRule,
	Group = renderGroup,
}
-- Never changed, only replaced: a formula that is being drawn keeps the handlers it started with.
local currentHandlers = builtins
local MathRenderer = {}

-- Replaces the handler for a kind of box. nil puts the built-in one back.
function MathRenderer.register(kind: string, handler: RenderHandler?)
	currentHandlers = table.clone(currentHandlers)
	currentHandlers[kind] = handler or builtins[kind]
end

function MathRenderer.getHandlers(): RendererRegistry
	return currentHandlers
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
		local object = handler(child, context)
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
