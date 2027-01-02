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

## Status

| Area | Constructs | Status |
| --- | --- | --- |
| Core math | Letters, digits, primes, Greek letters, operators, relations, arrows, functions, `\text`, `\mathrm`, `\operatorname`, spaces, escaped literals | Supported |
| Structured layout | Fractions (`\frac`, `\dfrac`, `\tfrac`, `\cfrac`), roots (`\sqrt`, `\sqrt[n]`), superscripts, subscripts, TeX spacing | Supported |
| Brackets | `\left...\right` with `\middle`, `\big` to `\Bigg`, angle, floor and ceiling brackets | Supported |
| Big operators | `\sum`, `\prod`, `\int`, `\iint`, `\iiint`, `\oint`, `\bigcup`, `\bigcap`, with limits | Supported |
| Matrices | `matrix`, `pmatrix`, `bmatrix`, `Bmatrix`, `vmatrix`, `Vmatrix`, `cases`, `\binom` | Supported |
| Extensibility | Custom box renderers for one formula (`options.renderers`) or the whole game (`RhoTeX.registerRenderer`), including `Fallback` measurement | Supported |

Any other command is drawn as its source code, and a custom `Fallback` handler can draw it instead.
The commands people ask for most that aren't drawn yet are listed under [Not supported yet](docs/latex-support.md#not-supported-yet).
See [LaTeX support](docs/latex-support.md) for the full command list and [Architecture and contributing](docs/architecture-and-contributing.md) for how RhoTeX works inside.

## Install

With [Wally](https://wally.run), add RhoTeX to the `[dependencies]` of your `wally.toml` and run `wally install`:

```toml
[dependencies]
RhoTeX = "tnought/rhotex@0.1.0"
```

Wally puts it into a `Packages` folder beside your `wally.toml`.
Map that folder in your Rojo project file, if it isn't mapped yet:

```json
"ReplicatedStorage": {
  "Packages": { "$path": "Packages" }
}
```

```luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RhoTeX = require(ReplicatedStorage.Packages.RhoTeX)
```

[Getting started](docs/getting-started.md#install) has the two commands that make types such as `RhoTeX.View` known to your editor after an install.

With [pesde](https://pesde.dev), run these in a project with the `roblox` target and [pesde's sync script for Rojo](https://docs.pesde.dev/guides/roblox/), which `pesde init` sets up:

```sh
pesde add tnought/rhotex --alias RhoTeX
pesde install
```

pesde puts it into `roblox_packages`.
Map that folder the same way, and require `ReplicatedStorage.roblox_packages.RhoTeX`.

Without a package manager, add the repository to your Rojo project (for example as a git submodule in `vendor/rhotex`) and map `src` inside `ReplicatedStorage`:

```json
"ReplicatedStorage": {
  "RhoTeX": { "$path": "vendor/rhotex/src" }
}
```

Without Rojo, build a model file from a local copy of the repository:

1. Run `rokit install` (requires [Rokit](https://github.com/rojo-rbx/rokit)).
2. Run `rojo build default.project.json --output RhoTeX.rbxm`.
3. In Roblox Studio, right-click `ReplicatedStorage`, choose **Insert from File**, and pick `RhoTeX.rbxm`.

The quick start below requires RhoTeX from `ReplicatedStorage.Packages.RhoTeX`, where Wally puts it.
The other samples in this documentation write `require(ReplicatedStorage.RhoTeX)`, which is where RhoTeX is without a package manager.
With pesde it is `ReplicatedStorage.roblox_packages.RhoTeX`.
Use the line that fits your install.

## Quick start

Put this in a `LocalScript`:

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

Use `[[ ]]` strings so backslashes stay as typed, and omit surrounding `$` signs.
If the formula has `]]` in it or ends in `]`, as in `\left[ x \right]`, write `[=[ ... ]=]` around it instead.
Set `ZIndexBehavior = Enum.ZIndexBehavior.Sibling` on script-created `ScreenGui` containers so raised parent ZIndex values do not hide child labels.

`RhoTeX.render` returns a `View` table:

| Field | Description |
| --- | --- |
| `view.root` | The mounted `GuiObject` to position, anchor, or scale with `UIScale` |
| `view.box` | The root layout `Box` (`width`, `ascent`, `descent` in pixels) |
| `view.errors` | What the parser couldn't read, with byte positions. A command that isn't supported isn't listed: it is drawn as its source ([the rule and its exceptions](docs/latex-support.md#broken-input-and-viewerrors)) |
| `view:unmount()` | Destroys `view.root` (safe to call more than once) |

`RhoTeX.layout(tex, options)` returns a table with just the `box` and the `errors`, and draws nothing: use it to check or measure a formula first.

## Examples

![The RhoTeX Studio showcase: a list of nine tabs, and six game screens with formulas in them](docs/showcase.png)

<sub>Studio showcase (<code>examples.project.json</code>): tab 3, Game Screens.</sub>

Runnable `--!strict` Luau scripts live in [`examples/`](examples/) and are checked by CI (formatting, linting, strict types under both solvers, and Rojo build):

- **Game screens**: [`GameScreens.luau`](examples/GameScreens.luau) (a damage tooltip, the price of many levels, pet odds, a quiz, a rotation matrix and a daily reward)
- **2D UI**: [`FormulaGallery.luau`](examples/FormulaGallery.luau), [`ReactiveFormulaCard.luau`](examples/ReactiveFormulaCard.luau), [`InlineBaseline.luau`](examples/InlineBaseline.luau), and two helpers: [`FitFormula.luau`](examples/FitFormula.luau) (keeps a formula inside its frame, on a phone too) and [`FormulaSlot.luau`](examples/FormulaSlot.luau) (for a formula that changes)
- **Typography and custom renderers**: [`TypographyAndRules.luau`](examples/TypographyAndRules.luau) and [`CustomFallbackRenderer.luau`](examples/CustomFallbackRenderer.luau)
- **3D world and player input**: [`WorldChalkboard.luau`](examples/WorldChalkboard.luau), [`PlayerFormulaBoardServer.luau`](examples/PlayerFormulaBoardServer.luau), and [`PlayerFormulaBoardClient.luau`](examples/PlayerFormulaBoardClient.luau)
- **Headless validation**: [`HeadlessValidation.luau`](examples/HeadlessValidation.luau) (checks a formula and estimates its size without creating any UI)

Most examples require RhoTeX with `require("../src")`, which works inside this repository, and some require a helper beside them, such as `./FormulaSlot` or `./FitFormula`.
In a copy in your game, copy those helpers too, and point the `../src` lines to where RhoTeX is, such as `ReplicatedStorage.Packages.RhoTeX`.

To try all nine tabs and the 3D `SurfaceGui`/`BillboardGui` scene interactively in Roblox Studio (mounted by [`StudioShowcase.luau`](examples/StudioShowcase.luau)):

```sh
rojo build examples.project.json --output rhotex-examples.rbxlx
```

Open `rhotex-examples.rbxlx` in Studio and press Play. See [Examples](docs/examples.md) for the full cookbook.

## Documentation

| Guide | What it covers |
| --- | --- |
| [Getting started](docs/getting-started.md) | Installation, containers, client vs server rendering, scaling, and baseline alignment |
| [Examples](docs/examples.md) | Runnable `--!strict` scripts in [`examples/`](examples/), practical UI recipes, and the Studio showcase place (`examples.project.json`) |
| [LaTeX support](docs/latex-support.md) | Every supported command, TeX spacing rules, fallbacks, and broken input |
| [Configuration](docs/configuration.md) | Every render option, which font draws each sign, `FontSpec` and `Font.fromId`, and custom text measurement |
| [Custom renderers](docs/custom-renderers.md) | `options.renderers`, `RhoTeX.registerRenderer`, `Box` payloads, the `\coin` example, outlines and gradients, and `EditableImage` integration |
| [Player input safety](docs/player-input-safety.md) | Roblox `TextService:FilterStringAsync()` rules, rate limiting, and a complete server script |
| [API reference](docs/api-reference.md) | The functions and strict Luau types of `RhoTeX`, what is stable across versions, and the internal modules behind it |
| [Architecture and contributing](docs/architecture-and-contributing.md) | Three-layer pipeline, how each kind of node is drawn, Lune/Studio tests, and CI checks |

## Text from players

Formulas authored by the developer need no filtering.
Any formula typed by a player, fetched from an external server, or loaded from saved user input must be filtered on the server with `TextService:FilterStringAsync()` (filtering both raw TeX and drawn text) and rate-limited to at most one submission per player every 60 seconds before other players see it.
Read [Player input safety](docs/player-input-safety.md) for the full compliance checklist and a copy-pasteable server script.

## Development

```sh
rokit install
lune run scripts/test
```

Pass part of a spec filename to filter tests (for example, `lune run scripts/test MathLayout`).
CI checks formatting (`stylua`), linting (`selene`), strict types (`luau-lsp` under both type solvers), unit tests (`lune`), Rojo builds (`default`, `test`, and `examples`), and what Wally and pesde would pack (`scripts/check-package.luau`).
See [Architecture and contributing](docs/architecture-and-contributing.md) for running the Studio test place (`test.project.json`).

## License

MIT, see [LICENSE](LICENSE).

RhoTeX is an independent project.
It isn't affiliated with or endorsed by Roblox Corporation or the LaTeX Project.

The rho in the logo comes from a KaTeX font and the name is drawn from STIX Two Text, both under the SIL Open Font License 1.1.
