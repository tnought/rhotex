# Custom renderers

`RhoTeX.registerRenderer(kind, handler, measure)` lets you replace how RhoTeX draws any kind of layout box without modifying the parser or layout engine.

## Registering a handler

```luau
RhoTeX.registerRenderer(kind: string, handler: RenderHandler?, measure: MeasureFallbackFn?)
```

### Rules and lifecycle

- **Built-in box kinds:** `"Text"`, `"Rule"`, `"Path"`, `"Group"`, and `"Fallback"` (placeholders and unsupported TeX).
  - `"Rule"` is every straight line: fraction bars, the bar of a root, the line under `⊆` and `⊇`, and brackets made of straight lines (tall `[ ]`, `| |` and `‖ ‖`, and `⌊ ⌋ ⌈ ⌉` at any size).
  - `"Path"` is every other shape: root signs, the other tall brackets, the tall slash, `⟨ ⟩` at any size, and the ring of `\oint`.
- **Reserved kind:** `MathLayout.BoxKind` also has `"SliceGlyph"`. Layout doesn't emit it, and there is no built-in handler for it.
- **One active handler per kind:** Registering a new handler replaces the previous one globally for all future `RhoTeX.render` calls.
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
| `"Group"` | `ruleY: number` on fraction groups; `text: string` on brackets made of straight lines (the character they stand for); empty table `{}` otherwise | `{ Box }` |
| `"Fallback"` | `text: string`, `rawTex: string`, `reason: string`, `font: FontSpec`, `fontSize: number` | `nil` |
| `"Path"` | `points: { MathShapes.Point }` (pixels inside the box), `thickness: number`, `text: string` (the character the shape stands for, such as `√`, or `""` for the ring of `\oint`, whose integral sign is a `"Text"` box) | `nil` |
| `"SliceGlyph"` (reserved) | Not emitted by layout | — |

For matrices, the one Phase 2 construct that isn't drawn yet, `box.payload.text` is currently the bracketed placeholder (for example `"[Matrix]"`), while `box.payload.rawTex` holds the full original TeX slice (for example `"\begin{matrix} a & b \end{matrix}"`) and `box.payload.reason` is `"Layout not yet implemented: <NodeKind>"`.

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

See [`examples/CustomFallbackRenderer.luau`](../examples/CustomFallbackRenderer.luau) for a self-contained runnable version (no uploaded asset required) that also styles Phase 2 `\sqrt{...}` boxes via `box.payload.rawTex` and overrides dimensions for one call with `options.measureFallback`.

## Example: styling `"Rule"` fraction bars and restoring defaults

Because `RhoTeX.registerRenderer` updates a global handler table, wrap temporary overrides in `pcall` and reset with `RhoTeX.registerRenderer(kind, nil)` so other formulas keep the default appearance:

```luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RhoTeX = require(ReplicatedStorage.RhoTeX)

local function renderAccentFraction(container: Instance, tex: string, accent: Color3): RhoTeX.View
	RhoTeX.registerRenderer("Rule", function()
		local bar = Instance.new("Frame")
		bar.BackgroundColor3 = accent
		bar.BackgroundTransparency = 0
		bar.BorderSizePixel = 0

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = bar
		return bar
	end)

	local ok, viewOrErr = pcall(function()
		return RhoTeX.render(container, tex, { fontSize = 32, color = Color3.new(1, 1, 1) })
	end)
	RhoTeX.registerRenderer("Rule", nil)
	if not ok then
		error(viewOrErr, 0)
	end
	return viewOrErr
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

local function registerOutlinedText(strokeColor: Color3, thickness: number)
	RhoTeX.registerRenderer("Text", function(box, context)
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
	end)
end
```

`UIStroke` outlines text only.
Roots, tall brackets and fraction bars are shapes, so give them an outline of their own through `"Path"` and `"Rule"` handlers if a formula has any.

Full runnable versions: [`examples/TypographyAndRules.luau`](../examples/TypographyAndRules.luau) and [`examples/WorldChalkboard.luau`](../examples/WorldChalkboard.luau).

## Plugging in an `EditableImage` renderer (Option B seam)

RhoTeX core stays on standard UI instances so experiences do not need **Enable Mesh / Image APIs** or `EditableImage` memory budgets.
If your experience needs custom bitmap or vector rasterization for unsupported environments (such as diagrams or custom notation), register a `"Fallback"` handler that draws into an `ImageLabel` backed by an `EditableImage` or pre-uploaded Creator Store asset and supplies matching metrics through `measure`.
Remember that player-supplied content drawn through a custom `Fallback` renderer must also be filtered before display (see [Player input safety](player-input-safety.md)).
