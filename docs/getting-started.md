# Getting started

This guide covers installing RhoTeX, mounting your first formula, and handling containers, scaling, alignment, and client vs server behavior.

## Install

### Rojo project

Place the repository in your project tree (for example as a git submodule at `vendor/rhotex`) and map its `src` folder inside `ReplicatedStorage` in your Rojo project file:

```json
"ReplicatedStorage": {
  "RhoTeX": { "$path": "vendor/rhotex/src" }
}
```

### Without Rojo (Roblox Studio)

Build a `.rbxlx` file from a local clone of the repository:

1. Install the pinned toolchain with `rokit install` (requires [Rokit](https://github.com/rojo-rbx/rokit)).
2. Build the library place file:

```sh
rojo build default.project.json --output rhotex.rbxlx
```

3. Open `rhotex.rbxlx` in Roblox Studio.
4. Copy `RhoTeX` from `ReplicatedStorage` into your place's `ReplicatedStorage`.

`default.project.json` packages only `src` as `ReplicatedStorage.RhoTeX`.
To run the test suite inside Studio, use `test.project.json` instead (see [Architecture and contributing](architecture-and-contributing.md#running-tests-in-roblox-studio)).

## Draw your first formula

Place this code in a `LocalScript`:

```luau
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RhoTeX = require(ReplicatedStorage.RhoTeX)

local gui = Instance.new("ScreenGui")
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.ResetOnSpawn = false
gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

local view = RhoTeX.render(gui, [[F = G\frac{m_1 m_2}{r^2}]], {
	fontSize = 40,
	color = Color3.new(1, 1, 1),
})
view.root.AnchorPoint = Vector2.new(0.5, 0.5)
view.root.Position = UDim2.fromScale(0.5, 0.5)
```

### String quoting rules

- Use Luau long strings (`[[...]]`) so backslashes stay as typed.
- In regular quoted strings (`"..."`), double every backslash (`"\\frac{a}{b}"`).
- Write only the math expression itself. Do not wrap it in `$` or `$$` delimiters.

## Containers and ZIndex behavior

The first argument to `RhoTeX.render` can be a `ScreenGui`, a `SurfaceGui`, a `BillboardGui`, a `Frame`, or any other `Instance` container.

A `ScreenGui` created from a script defaults to `ZIndexBehavior = Enum.ZIndexBehavior.Global`.
Under `Global`, any ancestor container with a higher `ZIndex` paints over the formula's child labels.
Setting `gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling` avoids that layering issue.

## Return value (`View`)

`RhoTeX.render` returns a `View` table:

| Field | Type | Description |
| --- | --- | --- |
| `view.root` | `GuiObject` | Root UI instance mounted inside `container`. Usually a transparent `Frame`, or a `TextLabel` for single-glyph or fallback expressions, or whatever a custom renderer returns. |
| `view.box` | `Box` | Root layout box with `width`, `ascent`, and `descent` in pixels. |
| `view.errors` | `{ string }` | Parser errors with byte positions. Empty when the input parsed cleanly. |
| `view:unmount()` | `(self: View) -> ()` | Calls `view.root:Destroy()`. Safe to call more than once. |

## Baseline alignment and scaling

### Aligning with surrounding text

The root box splits its total pixel height (`view.box.ascent + view.box.descent`) across the math baseline:

- The baseline sits `view.box.ascent` pixels below the top edge of `view.root`.
- To align a formula inline with a `TextLabel` whose baseline is at `labelBaselineY`, position `view.root` at `Y = labelBaselineY - view.box.ascent`.

### Responsive scaling

Layout coordinates and font sizes are computed in fixed pixels (`UDim2.fromOffset`) and do not automatically track screen size.
To scale a rendered formula proportionally without re-laying it out, parent a `UIScale` inside `view.root`:

```luau
local scale = Instance.new("UIScale")
scale.Scale = 1.25
scale.Parent = view.root
```

## Client vs server behavior and yielding

- **Font loading yield:** `RhoTeX.render` calls `TextService:GetTextBoundsAsync()` through `MathLayout` when using the default text measurer. The first call for a given font can yield while Roblox loads the font asset.
- **Snapshot isolation across yields:** `RhoTeX.render` reads `options.color` and snapshots the active renderer registry before layout begins, so any `RhoTeX.registerRenderer` call made while a render is yielding affects only subsequent `render` calls.
- **Server scripts:** `RhoTeX.render` also runs in server scripts. If `TextService:GetTextBoundsAsync()` cannot measure text on the server, the default measurer falls back to estimated glyph widths (`math.ceil(utf8Len * fontSize * 55 / 100)` pixels wide by `fontSize` pixels tall) without caching the failed estimate.
- **AutoLocalize:** Built-in text labels set `AutoLocalize = false` so Roblox does not collect single math symbols into the experience's localization table.

Next: see [LaTeX support](latex-support.md) for the full list of supported commands, or [Configuration](configuration.md) to customize fonts and layout ratios.
