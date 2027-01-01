# API reference

All modules use `--!strict` Luau and are checked under both Luau type solvers.
Callers need only the top-level `RhoTeX` module (`src/init.luau`).
The modules behind it (`MathParser`, `MathLayout`, `MathRenderer`, `MathShapes`, `MathSigns`) are described further down for those who read or change the source.

## Versions and what is stable

The stable API is what this page lists under `RhoTeX`: its four functions, its exported types, and the `payload` fields in the table of [Custom renderers](custom-renderers.md#box-and-payload-contract).
The exported types count by the fields that these pages document, whichever module defines them.
Within one minor line (every `0.1.x`) the stable API doesn't break: a patch release (`0.1.0` to `0.1.1`) only fixes.
Until `1.0.0`, the next minor version (`0.2.0`) may change it, and the [changelog](../CHANGELOG.md) says how.
Everything else is internal and can change in any release: requiring the other modules directly, their functions and types, the kinds of node in the syntax tree, and the wording of the strings in `errors`.
New commands arrive in minor versions.
A command that is drawn as its source today may then be drawn properly, and a custom `Fallback` handler stops receiving it.

## `RhoTeX` (`src/init.luau`)

### Exported types

```luau
export type Box = MathLayout.Box
export type Fonts = MathLayout.Fonts
export type FontSpec = MathLayout.FontSpec
export type MeasureFn = MathLayout.MeasureFn
export type MeasureFallbackFn = MathLayout.MeasureFallbackFn
export type FallbackMetrics = MathLayout.FallbackMetrics
export type RenderContext = MathRenderer.RenderContext
export type RenderHandler = MathRenderer.RenderHandler

export type Renderers = {
	Text: RenderHandler?,
	Rule: RenderHandler?,
	Path: RenderHandler?,
	Group: RenderHandler?,
	Fallback: RenderHandler?,
}

export type RenderOptions = MathLayout.LayoutOptions & MathParser.ParseOptions & {
	color: Color3?, -- black if omitted
	renderers: Renderers?, -- for this formula only, instead of the registered ones
}

export type Layout = {
	box: Box,
	errors: { string },
}

export type View = {
	root: GuiObject,
	box: Box,
	errors: { string },
	unmount: (self: View) -> (),
}
```

### `RhoTeX.render`

```luau
function RhoTeX.render(container: Instance, tex: string, options: RenderOptions?): View
```

Parses `tex`, lays out the AST, renders the box tree into Roblox `GuiObject` instances, parents the root `GuiObject` to `container`, and returns a `View`.

- Never throws on malformed LaTeX while the limits `maxDepth` and `maxTokens` are on (see [Configuration](configuration.md)); issues are returned in `view.errors`.
- May yield whenever the default `TextService` measurer meets a text whose width isn't cached, and for longest while a font loads.
- Snapshots `options.color` and active renderer handlers before layout begins.
- Draws each kind of box with its handler in `options.renderers` if supplied; otherwise with the one registered with `RhoTeX.registerRenderer`, or the built-in one.
- Uses `options.measureFallback` if supplied; otherwise uses the measurer registered with `RhoTeX.registerRenderer("Fallback", ...)`, if any. That one isn't used together with `options.renderers.Fallback`.
- Raises an error for an unknown kind in `options.renderers`, such as `text` instead of `Text`.

### `RhoTeX.registerRenderer`

```luau
function RhoTeX.registerRenderer(kind: string, handler: RenderHandler?, measure: MeasureFallbackFn?)
```

Replaces the global renderer handler for `kind` across all subsequent `RhoTeX.render` calls.
To change the look of one formula only, use `options.renderers`.

- Pass `handler = nil` to restore the built-in handler (and clear the registered `Fallback` measurer when `kind == "Fallback"`).
- Only `kind == "Fallback"` accepts `measure`; passing `measure` for any other kind raises `"Only Fallback accepts a measure function"`.
- Registering a new `"Fallback"` handler with `measure == nil` clears any previously registered `"Fallback"` measurer.
- Raises an error for an unknown kind, such as `"text"` instead of `"Text"`. A kind of your own isn't part of the stable API.

### `RhoTeX.layout`

```luau
function RhoTeX.layout(tex: string, options: RenderOptions?): Layout
```

Parses `tex` and lays it out, and draws nothing: it makes no UI object and calls no handler.
It gives the `box` and the `errors` that `RhoTeX.render` gives for the same `tex` and `options`.
One difference: on a `SurfaceGui`, `render` makes lines thicker unless `options.lineThickness` is set, and `layout` has no container to look at.
Pass `lineThickness = 0.06` for the box of a formula there.

- Use it to check a formula before showing it, to read its size, or to walk its boxes, for the text that players will read for example.
- `errors` lists what the parser couldn't read, and where the formula went over a limit. A command that isn't supported isn't listed: it is a box whose `kind` is `"Fallback"`, with its source in `payload.rawTex`. [Broken input](latex-support.md#broken-input-and-viewerrors) has the rule and its exceptions.
- Measures text as `render` does, with `TextService` unless `options.measureText` is given, so it may yield.
- Sizes a `Fallback` box as `render` does: with `options.measureFallback`, or else with the measurer registered with `RhoTeX.registerRenderer("Fallback", ...)`, which a `Fallback` handler in `options.renderers` switches off. Give a `measureFallback` that returns `nil` for a size that doesn't depend on what the game registered.
- Doesn't use `options.color`.

```luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RhoTeX = require(ReplicatedStorage.RhoTeX)

local function checkSyntax(tex: string): (boolean, { string })
	local result = RhoTeX.layout(tex, { maxDepth = 12, maxTokens = 256 })
	return #result.errors == 0, result.errors
end
```

See [`examples/HeadlessValidation.luau`](../examples/HeadlessValidation.luau) for a check that also lists every part that would be drawn as source code, and for a size estimate that never waits for a font.

### `RhoTeX.resolveFontFace`

```luau
function RhoTeX.resolveFontFace(spec: FontSpec): Font
```

Gives the Roblox `Font` that RhoTeX measured a `FontSpec` with.
A `"Text"` or `"Fallback"` handler of your own sets it as the `FontFace` of its label, from `box.payload.font`, so that the text is as wide as its box.

---

The modules from here on are internal: see [Versions and what is stable](#versions-and-what-is-stable).

## `MathParser` (`src/MathParser.luau`)

Pure Luau module with zero Roblox `Instance` or `game` dependencies.

### Exported types

```luau
export type GlyphStyle = "normal" | "italic" | "op"
-- "always" is above and below, "never" is beside, and "auto" depends on where the operator stands.
export type Limits = "auto" | "always" | "never"

export type RowNode = { kind: "Row", children: { AstNode } }
export type GlyphNode = { kind: "Glyph", text: string, style: GlyphStyle, limits: Limits? }
export type FracNode = { kind: "Frac", num: AstNode, den: AstNode, bar: boolean? } -- bar is false in \binom
export type SqrtNode = { kind: "Sqrt", index: AstNode?, body: AstNode, rawTex: string? }
export type ScriptNode = { kind: "Script", base: AstNode, sup: AstNode?, sub: AstNode? }
export type DelimNode = {
	kind: "Delim",
	left: string,
	right: string,
	body: AstNode,
	rest: { { symbol: string, body: AstNode } }?, -- one entry for each \middle: the bracket, and what follows it
	rawTex: string?,
}
export type BracketSide = "open" | "close" | "rel" | "ord"
export type BracketNode = { kind: "Bracket", symbol: string, size: number, side: BracketSide } -- size in text sizes
export type BigOpNode = {
	kind: "BigOp",
	symbol: string,
	lower: AstNode?,
	upper: AstNode?,
	limits: Limits?,
	rawTex: string?,
}
export type StyleNode = { kind: "Style", style: "display" | "text" } -- \displaystyle and \textstyle
export type MatrixNode = {
	kind: "Matrix",
	rows: { { AstNode } },
	delim: string?, -- the bracket on the left and the one on the right, or only the left one in cases
	align: "left"?, -- in cases; the columns of the others are centered
	rawTex: string?,
}
export type FallbackNode = { kind: "Fallback", rawTex: string, reason: string }

export type AstNode =
	| RowNode
	| GlyphNode
	| FracNode
	| SqrtNode
	| ScriptNode
	| DelimNode
	| BracketNode
	| BigOpNode
	| MatrixNode
	| StyleNode
	| FallbackNode

export type ParseOptions = {
	maxDepth: number?,  -- default 16
	maxTokens: number?, -- default 512
}

export type ParseResult = {
	ast: AstNode,
	errors: { string },
}
```

### `MathParser.parse`

```luau
function MathParser.parse(tex: string, options: ParseOptions?): ParseResult
```

Tokenizes and parses `tex` into an `AstNode` tree plus a list of human-readable error strings with 1-based byte positions.

Code outside RhoTeX calls [`RhoTeX.layout`](#rhotexlayout), which gives the same `errors`.

---

## `MathLayout` (`src/MathLayout.luau`)

Turns an `AstNode` tree into a pixel-coordinate `Box` tree.

### Exported types

```luau
export type BoxKind = "Group" | "Text" | "Rule" | "Path" | "Fallback"

export type Box = {
	kind: BoxKind,
	x: number,
	y: number,
	width: number,
	ascent: number,
	descent: number,
	payload: { [string]: any },
	children: { Box }?,
}

export type TextMetrics = {
	width: number,
	height: number,
}

export type FontSpec = {
	family: string,
	weight: Enum.FontWeight?,
	style: Enum.FontStyle?,
	fontFace: Font?,
}

export type MeasureFn = (text: string, font: FontSpec, fontSize: number) -> TextMetrics
export type RawMeasureFn = (text: string, font: Font, fontSize: number) -> TextMetrics?

export type FallbackMetrics = {
	width: number,
	ascent: number,
	descent: number,
}

export type MeasureFallbackFn = (rawTex: string, fontSize: number) -> FallbackMetrics?

export type Fonts = {
	normal: FontSpec?,
	italic: FontSpec?,
	op: FontSpec?,
	mono: FontSpec?,
	digit: FontSpec?, -- numbers, in the normal font if only that one is given
	symbol: FontSpec?, -- Greek letters and the signs most text fonts lack
}

export type LayoutOptions = {
	fontSize: number?,
	minFontSize: number?,
	fracScale: number?,
	scriptScale: number?,
	ascentRatio: number?,
	mathAxisRatio: number?,
	lineThickness: number?,
	fonts: Fonts?,
	measureText: MeasureFn?,
	measureFallback: MeasureFallbackFn?,
}
```

### Functions

- `MathLayout.layout(ast: AstNode, options: LayoutOptions?): Box` — Computes coordinates (`x`, `y`, `width`, `ascent`, `descent`) for every box in the AST. It has a rule for every kind of node. `Fallback` nodes, which show their source code, are left for commands and environments that aren't supported, for groups nested too deeply, and for a `\begin` without a name.
- `MathLayout.resolveFontFace(spec: FontSpec): Font` — Returns `spec.fontFace` when set, otherwise builds `Font.new(spec.family, spec.weight or Enum.FontWeight.Regular, spec.style or Enum.FontStyle.Normal)`.
- `MathLayout.newCachedMeasure(measure: RawMeasureFn, mayChange: ((text: string, font: Font) -> boolean)?): (MeasureFn, () -> ())` — Wraps a `RawMeasureFn` with a `4096`-entry cache and returns `(cachedMeasure, clearCache)`. Failed (`nil`) measurements fall back to `{ width = math.ceil(utf8Len * fontSize * 55 / 100), height = fontSize }` without caching. A width for which `mayChange(text, font)` returns `true` is used once and measured again next time; the built-in measurer says so for text with a sign that the font may lack (see [Configuration](configuration.md#text-measurement-and-caching)).
- `MathLayout.clearCache(): ()` — Clears the built-in `TextService` measurement cache.

---

## `MathRenderer` (`src/MathRenderer.luau`)

Converts a `Box` tree into Roblox `GuiObject` instances via a copy-on-write handler registry.

### Exported types

```luau
export type RenderContext = {
	color: Color3,
	renderBox: (box: Box) -> GuiObject,
}

export type RenderHandler = (box: Box, context: RenderContext) -> GuiObject?
export type RendererRegistry = { [string]: RenderHandler }
```

### Functions

- `MathRenderer.register(kind: string, handler: RenderHandler?)` — Replaces the active handler for `kind` by cloning the registry table. Passing `nil` restores the built-in handler (if one exists for `kind`). Accepts any kind, and doesn't change the measurer registered with `RhoTeX.registerRenderer("Fallback", ...)`.
- `MathRenderer.getHandlers(): RendererRegistry` — Returns the current handlers, by kind. The table is frozen, and registering a handler makes a new one.
- `MathRenderer.render(box: Box, color: Color3, registry: RendererRegistry?): GuiObject` — Renders `box` (and recursively its `children` via `context.renderBox`) using `registry` or the current active handlers, sets `Position` and `Size` on every returned `GuiObject`, and returns the unparented root `GuiObject`.

---

## `MathShapes` (`src/MathShapes.luau`)

The lines of root signs and tall brackets, as pure geometry without any Roblox objects.
A `"Path"` box carries them in `box.payload.lines`:

```luau
export type Line = { points: { Point }, thickness: number }

export type Point = {
	x: number, -- pixels inside the box
	y: number,
	inX: number, -- the handles that bend the line before and after the point, seen from the point
	inY: number,
	outX: number,
	outY: number,
}
```

## `MathSigns` (`src/MathSigns.luau`)

Which font draws each sign, how large and where, as plain numbers that `MathLayout` turns into labels.
It has no function to call.
