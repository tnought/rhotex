<h1>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/brand/logo-on-dark.svg">
    <img src="assets/brand/logo-on-light.svg" alt="RhoTeX" width="320">
  </picture>
</h1>

[![CI](https://github.com/tnought/rhotex/actions/workflows/ci.yml/badge.svg)](https://github.com/tnought/rhotex/actions/workflows/ci.yml)

LaTeX math, drawn natively in Roblox.

RhoTeX covers a subset of LaTeX and is written in strict Luau.
It uses ordinary Roblox UI objects (`TextLabel`, `Frame` and `Path2D`) with no `EditableImage` dependency, so it requires no Mesh / Image API access.
Each sign comes from the Roblox font that draws it most like LaTeX ([list and download sizes](docs/configuration.md#which-font-draws-each-sign)).

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/example-dark.png">
  <img src="docs/example.png" alt="Six formulas, each drawn twice: by LaTeX on the left, and by RhoTeX in Roblox on the right">
</picture>

<sub>Left: LaTeX, drawn with [KaTeX](https://katex.org). Right: RhoTeX at the same font size, captured in Roblox Studio. Both draw [the same source](docs/latex-support.md#formula-showcase).</sub>

## Install

**[Wally](https://wally.run/package/tnought/rhotex)**

```toml
RhoTeX = "tnought/rhotex@0.1.0"
```

**[pesde](https://pesde.dev/packages/tnought/rhotex)**

```sh
pesde add tnought/rhotex --alias RhoTeX
```

**Roblox Studio**: download [`RhoTeX.rbxm`](https://github.com/tnought/rhotex/releases/latest/download/RhoTeX.rbxm) and insert it into `ReplicatedStorage`.

[Getting started](docs/getting-started.md#install) covers the Rojo setup, types in your editor, and installing from source.

## Quick start

Put this in a `LocalScript`:

```luau
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- If you inserted RhoTeX.rbxm, use ReplicatedStorage.RhoTeX.
local RhoTeX = require(ReplicatedStorage.Packages.RhoTeX)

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

Use `[[ ]]` strings so backslashes stay as typed, and omit surrounding `$` signs.
If the formula has `]]` in it or ends in `]`, as in `\left[ x \right]`, write `[=[ ... ]=]` around it instead.

`RhoTeX.render` returns a `View` table:

| Field | Description |
| --- | --- |
| `view.root` | The mounted `GuiObject` to position, anchor, or scale with `UIScale` |
| `view.box` | The root layout `Box` (`width`, `ascent`, `descent` in pixels) |
| `view.errors` | What the parser couldn't read, with byte positions ([details](docs/latex-support.md#broken-input-and-viewerrors)) |
| `view:unmount()` | Destroys `view.root` (safe to call more than once) |

To check or measure a formula without drawing it, use `RhoTeX.layout(tex, options)`, which returns just the `box` and the `errors`.

## What it draws

| Area | Constructs |
| --- | --- |
| Core math | Letters, digits, primes, Greek letters, operators, relations, arrows, functions, `\text`, `\mathrm`, `\operatorname`, spaces, escaped literals |
| Structured layout | Fractions (`\frac`, `\dfrac`, `\tfrac`, `\cfrac`), roots (`\sqrt`, `\sqrt[n]`), superscripts, subscripts, TeX spacing |
| Brackets | `\left...\right` with `\middle`, `\big` to `\Bigg`, angle, floor and ceiling brackets |
| Big operators | `\sum`, `\prod`, `\int`, `\iint`, `\iiint`, `\oint`, `\bigcup`, `\bigcap`, with limits |
| Matrices | `matrix`, `pmatrix`, `bmatrix`, `Bmatrix`, `vmatrix`, `Vmatrix`, `cases`, `\binom` |

Any other command is drawn as its source code ([not supported yet](docs/latex-support.md#not-supported-yet)), unless you draw it yourself with a [custom renderer](docs/custom-renderers.md).

## Examples

![The RhoTeX Studio showcase: a list of nine tabs, and six game screens with formulas in them](docs/showcase.png)

The [examples guide](docs/examples.md) lists every script in [`examples/`](examples/), with recipes to copy, and shows how to open this showcase in Studio.

## Documentation

| Guide | What it covers |
| --- | --- |
| [Getting started](docs/getting-started.md) | Installing, containers, scaling, alignment |
| [Examples](docs/examples.md) | Scripts, recipes, and the Studio showcase |
| [LaTeX support](docs/latex-support.md) | Every command, spacing, and broken input |
| [Configuration](docs/configuration.md) | Render options and fonts |
| [Custom renderers](docs/custom-renderers.md) | Drawing boxes and commands your own way |
| [Player input safety](docs/player-input-safety.md) | Filtering and rate limits, with a server script |
| [API reference](docs/api-reference.md) | Functions, types, and what is stable |
| [Architecture and contributing](docs/architecture-and-contributing.md) | How it works, tests, and CI |

## Text from players

Formulas authored by the developer need no filtering.
Any formula typed by a player, fetched from an external server, or loaded from saved user input must be filtered on the server with `TextService:FilterStringAsync()` (filtering both raw TeX and drawn text) and rate-limited to at most one submission per player every 60 seconds before other players see it.
Read [Player input safety](docs/player-input-safety.md) for the full compliance checklist and a copy-pasteable server script.

## Development

```sh
rokit install
lune run scripts/test
```

[Architecture and contributing](docs/architecture-and-contributing.md) covers the Studio tests, the CI checks, and publishing.

## License

MIT, see [LICENSE](LICENSE).

RhoTeX is an independent project.
It isn't affiliated with or endorsed by Roblox Corporation or the LaTeX Project.

The rho in the logo comes from a KaTeX font and the name is drawn from STIX Two Text, both under the SIL Open Font License 1.1.
