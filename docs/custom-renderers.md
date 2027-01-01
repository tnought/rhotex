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
  - `"Rule"` is every straight line: fraction bars, the bar of a root, the line under `⊆` and `⊇`, and brackets made of straight lines (tall `[ ]`, `| |` and `‖ ‖`, and `⌊ ⌋ ⌈ ⌉` at any size).
  - `"Path"` is every other shape: root signs, the other tall brackets, the tall slash, `⟨ ⟩` at any size, and the ring of `\oint`.
- **Reserved kind:** `MathLayout.BoxKind` also has `"SliceGlyph"`. Layout doesn't emit it, and there is no built-in handler for it.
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
| `"Text"` | `text: string`, `style: GlyphStyle`, `font: FontSpec`, `fontSize: number` | `nil` |
| `"Rule"` | `thickness: number` | `nil` |
| `"Group"` | `ruleY: number` on fractions with a bar; `text: string` on brackets made of straight lines (the character they stand for); empty table `{}` otherwise | `{ Box }` |
| `"Fallback"` | `text: string`, `rawTex: string`, `reason: string`, `font: FontSpec`, `fontSize: number` | `nil` |
| `"Path"` | `points: { MathShapes.Point }` (pixels inside the box), `thickness: number`, `text: string` (the character the shape stands for, such as `√`, or `""` for the ring of `\oint`, whose integral sign is a `"Text"` box) | `nil` |
| `"SliceGlyph"` (reserved) | Not emitted by layout | — |

Roots, `\left...\right`, big operators and matrices used to arrive here as `Fallback` boxes.
RhoTeX draws them itself now, so a custom `Fallback` handler only receives commands and environments that aren't supported, and groups nested too deeply.

To resolve `box.payload.font` into a Roblox `Font` matching what `MathLayout` measured, call `MathLayout.resolveFontFace(box.payload.font)` from `ReplicatedStorage.RhoTeX.MathLayout`.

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

## Example: outlined `"Text"` glyphs for 3D `BillboardGui` readability

Use `MathLayout.resolveFontFace(box.payload.font)` when replacing `"Text"` so the rendered `Font` matches the font `MathLayout` measured, and keep `AutoLocalize = false`:

```luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RhoTeX = require(ReplicatedStorage.RhoTeX)
local MathLayout = require(ReplicatedStorage.RhoTeX.MathLayout)

local function makeOutlinedText(strokeColor: Color3, thickness: number): RhoTeX.RenderHandler
	return function(box, context)
		local label = Instance.new("TextLabel")
		label.Text = box.payload.text
		label.FontFace = MathLayout.resolveFontFace(box.payload.font)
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

`UIStroke` outlines text only.
Roots, tall brackets and fraction bars are shapes, so give them an outline of their own through `"Path"` and `"Rule"` handlers if a formula has any.

Full runnable versions: [`examples/TypographyAndRules.luau`](../examples/TypographyAndRules.luau) and [`examples/WorldChalkboard.luau`](../examples/WorldChalkboard.luau).

## Plugging in an `EditableImage` renderer (Option B seam)

RhoTeX core stays on standard UI instances so experiences do not need **Enable Mesh / Image APIs** or `EditableImage` memory budgets.
If your experience needs custom bitmap or vector rasterization for unsupported environments (such as diagrams or custom notation), register a `"Fallback"` handler that draws into an `ImageLabel` backed by an `EditableImage` or pre-uploaded Creator Store asset and supplies matching metrics through `measure`.
Remember that player-supplied content drawn through a custom `Fallback` renderer must also be filtered before display (see [Player input safety](player-input-safety.md)).
