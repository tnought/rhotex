# Getting started

This guide covers installing RhoTeX, mounting your first formula, and handling containers, scaling, alignment, and client vs server behavior.

## Install

### Wally

Add RhoTeX to the `[dependencies]` of your `wally.toml`:

```toml
[dependencies]
RhoTeX = "tnought/rhotex@0.1.0"
```

Run `wally install`.
Wally puts RhoTeX into a `Packages` folder beside your `wally.toml`, under the name on the left of the dependency line.
Map that folder in your Rojo project file, if it isn't mapped yet:

```json
"ReplicatedStorage": {
  "Packages": { "$path": "Packages" }
}
```

Then require it from there:

```luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RhoTeX = require(ReplicatedStorage.Packages.RhoTeX)
```

The file that Wally writes into `Packages` doesn't pass a package's types on, so `RhoTeX.View` and the others are unknown to your editor and to `luau-lsp analyze` at first.
[wally-package-types](https://github.com/JohnnyMorganz/wally-package-types) adds them; with Rokit, `rokit add JohnnyMorganz/wally-package-types` installs it.
Run these two commands after each `wally install`:

```sh
rojo sourcemap default.project.json --output sourcemap.json
wally-package-types --sourcemap sourcemap.json Packages/
```

`0.1.0` in `wally.toml` accepts every `0.1.x` release and no `0.2.0`; [Versions and what is stable](api-reference.md#versions-and-what-is-stable) says what each may change.
`wally install` keeps the version that your `wally.lock` names.
To move to a newer `0.1.x`, run `wally update`, which updates every dependency of your project, and then the two commands above again.

### pesde

Your project needs the `roblox` target and pesde's sync script for Rojo.
For a new project, `pesde init` sets up both: pick `roblox`, then `pesde/scripts_rojo` ([pesde's guide](https://docs.pesde.dev/guides/roblox/)).
Then run:

```sh
pesde add tnought/rhotex --alias RhoTeX
pesde install
```

pesde puts RhoTeX into a `roblox_packages` folder, under the alias.
Map that folder in your Rojo project file, if it isn't mapped yet:

```json
"ReplicatedStorage": {
  "roblox_packages": { "$path": "roblox_packages" }
}
```

Then require `ReplicatedStorage.roblox_packages.RhoTeX`.
Types such as `RhoTeX.View` need no extra commands here.

### Rojo project, without a package manager

Place the repository in your project tree (for example as a git submodule at `vendor/rhotex`) and map its `src` folder inside `ReplicatedStorage` in your Rojo project file:

```json
"ReplicatedStorage": {
  "RhoTeX": { "$path": "vendor/rhotex/src" }
}
```

### Roblox Studio, without Rojo

1. Download [`RhoTeX.rbxm`](https://github.com/tnought/rhotex/releases/latest/download/RhoTeX.rbxm) from the latest release.
2. In Roblox Studio, right-click `ReplicatedStorage` and choose **Insert from File**.
3. Pick `RhoTeX.rbxm`.

To build the file yourself from a clone of the repository, install the pinned tools with `rokit install` (requires [Rokit](https://github.com/rojo-rbx/rokit)), then run:

```sh
rojo build default.project.json --output RhoTeX.rbxm
```

`default.project.json` holds only `src`, as one `ModuleScript` called `RhoTeX`.
The first formula below requires RhoTeX from `ReplicatedStorage.Packages.RhoTeX`, where Wally puts it.
The other samples on these pages write `require(ReplicatedStorage.RhoTeX)`, which is where RhoTeX is without a package manager.
With pesde it is `ReplicatedStorage.roblox_packages.RhoTeX`.
Use the line that fits your install.
To run the test suite inside Studio, use `test.project.json` instead (see [Architecture and contributing](architecture-and-contributing.md#running-tests-and-examples-in-roblox-studio)).

## Draw your first formula

Place this code in a `LocalScript`:

```luau
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RhoTeX = require(ReplicatedStorage.Packages.RhoTeX) -- or the path that fits your install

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
- If the formula has `]]` in it or ends in `]`, as in `\left[ x \right]`, write `[=[ ... ]=]` around it instead.
- In regular quoted strings (`"..."`), double every backslash (`"\\frac{a}{b}"`).
- Write only the math expression itself. Do not wrap it in `$` or `$$` delimiters.

## Containers and ZIndex behavior

The first argument to `RhoTeX.render` can be a `ScreenGui`, a `SurfaceGui`, a `BillboardGui`, a `Frame`, or any other `Instance` container.

A `ScreenGui` created from a script defaults to `ZIndexBehavior = Enum.ZIndexBehavior.Global`.
Under `Global`, any ancestor container with a higher `ZIndex` paints over the formula's child labels.
Setting `gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling` avoids that layering issue.

### Mounting on a `SurfaceGui`

```luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RhoTeX = require(ReplicatedStorage.RhoTeX)

local function mountChalkboardFormula(boardPart: BasePart, tex: string): RhoTeX.View
	local surface = Instance.new("SurfaceGui")
	surface.Face = Enum.NormalId.Front
	surface.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	surface.PixelsPerStud = 64
	surface.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	surface.Parent = boardPart

	local view = RhoTeX.render(surface, tex, {
		fontSize = 44,
		color = Color3.fromRGB(242, 246, 238),
	})
	view.root.AnchorPoint = Vector2.new(0.5, 0.5)
	view.root.Position = UDim2.fromScale(0.5, 0.5)
	return view
end
```

Roblox doesn't smooth lines in the 3D world, so thin ones fade before the letters do when a player walks away.
On a `SurfaceGui`, RhoTeX therefore draws fraction bars, roots and thin signs such as `−` and `=` heavier than on a screen.
The option [`lineThickness`](configuration.md#render-options) changes how heavy they are.
If you draw into a `Frame`, put it into the `SurfaceGui` before you call `RhoTeX.render`, because that's when RhoTeX looks for one.

See [`examples/WorldChalkboard.luau`](../examples/WorldChalkboard.luau) for a complete `SurfaceGui` chalkboard and `BillboardGui` overhead tag demo.

## Return value (`View`) and updating formulas

`RhoTeX.render` returns a `View` table:

| Field | Type | Description |
| --- | --- | --- |
| `view.root` | `GuiObject` | Root UI instance mounted inside `container`. Usually a transparent `Frame`, or a `TextLabel` for a formula that is one piece of text, such as `x`, `12` or an unsupported command, or whatever a custom renderer returns. |
| `view.box` | `Box` | Root layout box with `width`, `ascent`, and `descent` in pixels. |
| `view.errors` | `{ string }` | What the parser couldn't read, with byte positions. A command that RhoTeX doesn't support isn't listed: it is a `Fallback` box in `view.box`, drawn as its source. [Broken input](latex-support.md#broken-input-and-viewerrors) has the rule and its exceptions. |
| `view:unmount()` | `(self: View) -> ()` | Calls `view.root:Destroy()`. Safe to call more than once. |

To change the formula in an existing `Frame`, render the new one and then call `view:unmount()` on the one before it.
`RhoTeX.render` can wait for a font, so a second change can come before the first is drawn, and an older formula can even finish last.
Count the changes, as `newest` does here, so that only the newest formula stays.
Check `#view.errors` if the input can be malformed:

```luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RhoTeX = require(ReplicatedStorage.RhoTeX)

local function makeUpdater(stage: Frame, warningLabel: TextLabel): (tex: string) -> ()
	local current: RhoTeX.View? = nil
	local newest = 0

	return function(tex)
		newest += 1
		local call = newest
		local view = RhoTeX.render(stage, tex, { fontSize = 32, color = Color3.new(1, 1, 1) })
		if call ~= newest then
			view:unmount() -- a newer formula has taken its place
			return
		end

		if current then
			current:unmount()
		end
		current = view
		view.root.AnchorPoint = Vector2.new(0.5, 0.5)
		view.root.Position = UDim2.fromScale(0.5, 0.5)
		warningLabel.Text = table.concat(view.errors, " | ")
	end
end
```

[`examples/FormulaSlot.luau`](../examples/FormulaSlot.luau) is a helper that does this, and also fits the formula into its frame.
See [`examples/ReactiveFormulaCard.luau`](../examples/ReactiveFormulaCard.luau) for an interactive editor whose formulas always fit in their card.

## Baseline alignment and scaling

### Aligning with surrounding text

The root box splits its total pixel height (`view.box.ascent + view.box.descent`) across the math baseline:

- The baseline sits `view.box.ascent` pixels below the top edge of `view.root`.
- To align a formula inline with a `TextLabel` whose baseline is at `labelBaselineY`, position `view.root` at `Y = labelBaselineY - view.box.ascent`:

```luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RhoTeX = require(ReplicatedStorage.RhoTeX)

local function alignNextToLabel(row: Frame, label: TextLabel, labelBaselineY: number, tex: string): RhoTeX.View
	local view = RhoTeX.render(row, tex, {
		fontSize = label.TextSize,
		color = label.TextColor3,
	})
	local xOffset = label.Position.X.Offset + label.Size.X.Offset + 6
	view.root.Position = UDim2.fromOffset(xOffset, labelBaselineY - view.box.ascent)
	return view
end
```

See [`examples/InlineBaseline.luau`](../examples/InlineBaseline.luau) for a complete `TextService` measurement helper and toggleable baseline guide.

### Responsive scaling

Layout coordinates and font sizes are computed in fixed pixels (`UDim2.fromOffset`) and do not automatically track screen size.
To scale a rendered formula proportionally without re-laying it out, parent a `UIScale` inside `view.root`:

```luau
local scale = Instance.new("UIScale")
scale.Scale = 1.25
scale.Parent = view.root
```

Roots and tall brackets follow the `UIScale` too, including the thickness of their lines.
No line gets thinner than a pixel, because Roblox would leave it out in some places.
To keep a formula inside its frame on every screen, use the helper in [`examples/FitFormula.luau`](../examples/FitFormula.luau).

### Fading

To fade a formula, draw it in a `CanvasGroup` and change the `GroupTransparency` of the group.
Its `ScreenGui` needs `ZIndexBehavior = Enum.ZIndexBehavior.Sibling`.
Changing each object's own transparency doesn't work for roots and tall brackets, because scripts can't change that of a `Path2D`.

```luau
local TweenService = game:GetService("TweenService")

local group = Instance.new("CanvasGroup")
group.BackgroundTransparency = 1
group.Parent = gui

local view = RhoTeX.render(group, [[\sqrt{x^2 + 1}]], { fontSize = 40, color = Color3.new(1, 1, 1) })

-- Slanted letters lean out of their box a little, and a CanvasGroup cuts off what is outside it.
local margin = 10
view.root.Position = UDim2.fromOffset(margin, margin)
group.Size = view.root.Size + UDim2.fromOffset(margin * 2, margin * 2)

TweenService:Create(group, TweenInfo.new(0.5), { GroupTransparency = 1 }):Play()
```

Keep the group as small as the formula, and use one only where something fades: on weaker devices, Roblox draws a `CanvasGroup` less sharply.

## Client vs server behavior and yielding

- **Font loading yield:** `RhoTeX.render` calls `TextService:GetTextBoundsAsync()` through `MathLayout` when using the default text measurer.
  Any text whose width isn't cached can yield, and the first use of a font takes longest, because Roblox loads the font then.
  Roblox downloads most of the default fonts the first time a formula needs them, and the formula appears once they are there.
  The letters take 0.3 MB and a few tenths of a second, but arrows come from a font of 5.8 MB. [Configuration](configuration.md#which-font-draws-each-sign) lists them all.
  To have them ready before the first formula shows, draw your formulas once when the game starts:

  ```luau
  task.spawn(function()
  	for _, tex in ipairs({ [[x \to \infty]], [[\sum_{k=0}^{n} k]] }) do
  		RhoTeX.render(Instance.new("Folder"), tex):unmount()
  	end
  end)
  ```
- **Snapshot isolation across yields:** `RhoTeX.render` reads `options.color` and snapshots the active renderer registry before layout begins, so any `RhoTeX.registerRenderer` call made while a render is yielding affects only subsequent `render` calls. To change the look of one formula only, use `options.renderers`.
- **Server scripts:** `RhoTeX.render` also runs in server scripts. Players see everything it draws there, roots and tall brackets included. If `TextService:GetTextBoundsAsync()` cannot measure text on the server, the default measurer falls back to estimated glyph widths (`math.ceil(utf8Len * fontSize * 55 / 100)` pixels wide by `fontSize` pixels tall) without caching the failed estimate.
- **AutoLocalize:** Built-in text labels set `AutoLocalize = false` so Roblox does not collect single math symbols into the experience's localization table.

Next: browse the runnable [Examples](examples.md), check [LaTeX support](latex-support.md) for the full list of supported commands, or read [Configuration](configuration.md) to customize fonts and layout ratios.
