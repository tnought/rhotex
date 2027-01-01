# Custom renderers

RhoTeX draws every kind of layout box with a handler of its own.
You can replace any of them without modifying the parser or layout engine, for one formula or for your whole game.

## Handlers for one formula

Pass them in `options.renderers`, by the kind of box they draw:

```luau
RhoTeX.render(container, tex, { renderers = { Rule = drawRule, Text = drawText } })
```

They replace the registered handlers for this formula only, so nothing has to be put back afterwards.
A `"Fallback"` handler goes together with `options.measureFallback`, which gives the size of its drawing.
Without that, the drawing gets the size of the source text, even if your game has registered a `measure` function.

Use this for a look that only some formulas have.
For commands of your own that should work everywhere, register a handler once when your game starts.

## Handlers for the whole game

```luau
RhoTeX.registerRenderer(kind: string, handler: RenderHandler?, measure: MeasureFallbackFn?)
```

### Rules and lifecycle

- **Built-in box kinds:** `"Text"`, `"Rule"`, `"Path"`, `"Group"`, and `"Fallback"` (unsupported TeX). Any other name raises an error, here and in `options.renderers`.
  - `"Rule"` is every straight line: fraction bars, the bar of a root, and brackets made of straight lines (tall `[ ]`, `| |` and `‖ ‖`, and `⌊ ⌋ ⌈ ⌉` at any size). If `fonts.symbol` is a font of your own, it is also the line under `⊆` and `⊇`.
  - `"Path"` is every other shape: root signs, the other tall brackets, the tall slash, and `⟨ ⟩` at any size.
- **One active handler per kind:** Registering a new handler replaces the previous one globally for all future `RhoTeX.render` calls.
  - Don't register a handler for one formula and remove it again afterwards. `RhoTeX.render` can wait for a font, and every formula drawn meanwhile would get the handler too. Use `options.renderers` instead.
- **Yield-safe snapshotting:** `RhoTeX.render` snapshots the active handlers before layout begins, so registering a handler while another render is yielding on font loading only affects later `render` calls.
- **Handler contract:** `handler(box, context)` receives the laid-out `Box` and `context` (`{ color: Color3, renderBox: (box: Box) -> GuiObject }`), and returns a `GuiObject` or `nil`.
  - RhoTeX overwrites `Position = UDim2.fromOffset(box.x, box.y)` and `Size = UDim2.fromOffset(box.width, box.ascent + box.descent)` on the returned `GuiObject`.
  - Returning `nil` falls back to the built-in handler for that kind (if one exists).
  - Returning anything other than a `GuiObject` (or `nil` for a kind without a built-in handler) throws an error.
- **`measure` is `Fallback`-only:** Passing a `measure` function for any kind other than `"Fallback"` throws `"Only Fallback accepts a measure function"`.
  - `measure(rawTex, fontSize)` returns `{ width: number, ascent: number, descent: number }` (named fields, not a positional list) in pixels, or `nil` to keep the built-in monospace measurement.
  - Registering a new `"Fallback"` handler without a `measure` argument clears any previously registered `"Fallback"` measurer.
  - Passing `options.measureFallback` to `RhoTeX.render` overrides the registered measurer for that single call.
- **Restoring defaults:** Call `RhoTeX.registerRenderer(kind, nil)` to restore the built-in handler (and clear the registered `"Fallback"` measurer when `kind == "Fallback"`).

## Box and payload contract

Every `Box` has `kind`, `x`, `y`, `width`, `ascent`, `descent`, `payload`, and optional `children`:

| `box.kind` | `box.payload` fields | `box.children` |
| --- | --- | --- |
| `"Text"` | `text: string`, `style: GlyphStyle`, `font: FontSpec`, `fontSize: number`, and `stroke: number` on thin signs that should look heavier | `nil` |
| `"Rule"` | `thickness: number` | `nil` |
| `"Group"` | `ruleY: number` on fractions with a bar; `text: string` on signs, primes, and brackets made of straight lines (the character they stand for); empty table `{}` otherwise | `{ Box }` |
| `"Fallback"` | `text: string`, `rawTex: string`, `reason: string`, `font: FontSpec`, `fontSize: number` | `nil` |
| `"Path"` | `lines: { Line }` (each has its `points`, in pixels inside the box, and a `thickness`), `text: string` (the character the lines stand for, such as `√`) | `nil` |

`GlyphStyle` is `"normal" | "italic" | "op"`.
A `Line` is `{ points: { Point }, thickness: number }`.
A `Point` is `{ x, y, inX, inY, outX, outY }`, six numbers in pixels: where the point is, and the two handles that bend the line before and after it, seen from the point.

A sign such as `+` or `\sum` is a `"Group"` with its `"Text"` labels inside.
They are often larger than the group, because fonts leave room around a sign, and some fonts have its shape under another character.
So read the sign from the group's `payload.text`.

On a `SurfaceGui`, or with a larger [`lineThickness`](configuration.md#render-options), the labels of signs made of thin lines also have a `stroke`, in pixels.
The built-in handler gives them a `UIStroke` of that thickness in the formula's color, so that they don't fade before the letters do.

A curved bracket is one line, and a root is two: the whole sign, and a heavier line where it goes down.

Large signs can have a `fontSize` above 100, but Roblox draws no text that large.
A `"Text"` handler therefore gets a box of at most 100 pixels, and RhoTeX enlarges what it returns, together with any outline on it.

A custom `Fallback` handler receives only commands and environments that aren't supported, groups nested too deeply, and a `\begin` without a name.
When a later version of RhoTeX draws one of those commands itself, the handler stops receiving it (see [Versions and what is stable](api-reference.md#versions-and-what-is-stable)).

To resolve `box.payload.font` into the Roblox `Font` that RhoTeX measured, call `RhoTeX.resolveFontFace(box.payload.font)`.

## Example: drawing `\coin` as an image

```luau
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RhoTeX = require(ReplicatedStorage.RhoTeX)

local gui = Instance.new("ScreenGui")
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

RhoTeX.registerRenderer("Fallback", function(box)
	if box.payload.rawTex ~= "\\coin" then
		return nil
	end
	local image = Instance.new("ImageLabel")
	image.BackgroundTransparency = 1
	image.Image = "rbxassetid://YOUR_IMAGE_ID"
	return image
end, function(rawTex, fontSize)
	if rawTex ~= "\\coin" then
		return nil
	end
	return {
		width = fontSize,
		ascent = math.round(fontSize * 0.8),
		descent = math.round(fontSize * 0.2),
	}
end)

RhoTeX.render(gui, [[5\coin + 3\coin = 8\coin]])
```

See [`examples/CustomFallbackRenderer.luau`](../examples/CustomFallbackRenderer.luau) for a self-contained runnable version (no uploaded asset required) that also draws `\key{E}` as a keycap, with the argument read from `box.payload.rawTex`, and overrides dimensions for one call with `options.measureFallback`.

## Example: fraction bars in a color of their own

```luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RhoTeX = require(ReplicatedStorage.RhoTeX)

local function makeRule(color: Color3): RhoTeX.RenderHandler
	return function()
		local bar = Instance.new("Frame")
		bar.BackgroundColor3 = color
		bar.BorderSizePixel = 0

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = bar
		return bar
	end
end

local function renderAccentFraction(container: Instance, tex: string, accent: Color3): RhoTeX.View
	return RhoTeX.render(container, tex, {
		fontSize = 32,
		color = Color3.new(1, 1, 1),
		renderers = { Rule = makeRule(accent) },
	})
end
```

The handler draws every straight line of the formula.
In `\sqrt{\frac{a}{b}}` it also colors the bar of the root, while the sign itself keeps `options.color`.
Tall brackets made of straight lines are colored too, with three lines for each `[`.

Unlike the built-in handler, this one doesn't keep a bar at least a pixel thick when a `UIScale` makes the formula smaller, and Roblox leaves out thinner ones in some places.
If that can happen in your game, use a larger [`lineThickness`](configuration.md#render-options).

## Example: outlined `"Text"` glyphs for 3D `BillboardGui` readability

Use `RhoTeX.resolveFontFace(box.payload.font)` when replacing `"Text"` so the rendered `Font` matches the font that was measured, and keep `AutoLocalize = false`:

```luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RhoTeX = require(ReplicatedStorage.RhoTeX)

local function makeOutlinedText(strokeColor: Color3, thickness: number): RhoTeX.RenderHandler
	return function(box, context)
		local label = Instance.new("TextLabel")
		label.Text = box.payload.text
		label.FontFace = RhoTeX.resolveFontFace(box.payload.font)
		label.TextSize = box.payload.fontSize
		label.TextColor3 = context.color
		label.BackgroundTransparency = 1
		label.BorderSizePixel = 0
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.TextYAlignment = Enum.TextYAlignment.Top
		label.RichText = false
		label.AutoLocalize = false

		local stroke = Instance.new("UIStroke")
		stroke.Color = strokeColor
		stroke.Thickness = thickness
		stroke.Parent = label
		return label
	end
end
```

Pass it as `renderers = { Text = makeOutlinedText(Color3.new(0, 0, 0), 2) }`.

Full runnable versions: [`examples/TypographyAndRules.luau`](../examples/TypographyAndRules.luau) and [`examples/WorldChalkboard.luau`](../examples/WorldChalkboard.luau).

## Outlines and gradients for a whole formula

`UIStroke` and `UIGradient` don't treat everything in a formula alike:

| | Text | Fraction bars and straight brackets (`"Rule"`) | Roots and curved brackets (`"Path"`) |
| --- | --- | --- | --- |
| `UIStroke` | outlines each letter | outlines each line | no effect in the `Path2D`, and a box around its frame |
| `UIGradient` | works | works | works in the `Path2D`, but not in its frame |

**An outline:** a `Path2D` gets one from a thicker copy of itself below it.
So does a label that has a `UIStroke` already, such as a thin sign on a `SurfaceGui`, because Roblox draws only one for each label.
Call this helper after the formula has its final scale, because the copies keep their thickness:

```luau
local function addOutline(view: RhoTeX.View, color: Color3, thickness: number)
	local objects = view.root:GetDescendants()
	table.insert(objects, view.root)
	for _, object in ipairs(objects) do
		if object:IsA("Path2D") then
			local below = object:Clone()
			below.Color3 = color
			below.Thickness += 2 * thickness
			below.ZIndex -= 1
			below.Parent = object.Parent
		elseif object:IsA("TextLabel") and object:FindFirstChildOfClass("UIStroke") then
			local below = object:Clone()
			local stroke = below:FindFirstChildOfClass("UIStroke") :: UIStroke
			below.TextColor3, stroke.Color = color, color
			stroke.Thickness += thickness
			below.ZIndex -= 1
			below.Parent = object.Parent
		elseif object:IsA("TextLabel") or (object:IsA("Frame") and object.BackgroundTransparency == 0) then
			local stroke = Instance.new("UIStroke")
			stroke.Color = color
			stroke.Thickness = thickness
			stroke.Parent = object
		end
	end
end
```

**One gradient across the formula:** draw it white in a `CanvasGroup`, as for [fading](getting-started.md#fading), and put the `UIGradient` in the group.

## Plugging in an `EditableImage` renderer (Option B seam)

RhoTeX core stays on standard UI instances so experiences do not need **Enable Mesh / Image APIs** or `EditableImage` memory budgets.
If your experience needs custom bitmap or vector rasterization for unsupported environments (such as diagrams or custom notation), register a `"Fallback"` handler that draws into an `ImageLabel` backed by an `EditableImage` or pre-uploaded Creator Store asset and supplies matching metrics through `measure`.
Remember that player-supplied content drawn through a custom `Fallback` renderer must also be filtered before display (see [Player input safety](player-input-safety.md)).
