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

![Six formulas drawn by RhoTeX in Roblox Studio](docs/example.png)

## Status

| Area | Constructs | Status |
| --- | --- | --- |
| Core math | Letters, digits, primes, Greek letters, operators, relations, arrows, functions, `\text`, `\mathrm`, `\operatorname`, spaces, escaped literals | Supported |
| Structured layout | Fractions (`\frac`, `\dfrac`, `\tfrac`, `\cfrac`), roots (`\sqrt`, `\sqrt[n]`), superscripts, subscripts, TeX spacing | Supported |
| Brackets | `\left...\right` with `\middle`, `\big` to `\Bigg`, angle, floor and ceiling brackets | Supported |
| Big operators | `\sum`, `\prod`, `\int`, `\iint`, `\iiint`, `\oint`, `\bigcup`, `\bigcap`, with limits | Supported |
| Matrices | `matrix`, `pmatrix`, `bmatrix`, `Bmatrix`, `vmatrix`, `Vmatrix`, `cases`, `\binom` | Supported |
| Extensibility | Custom box renderers for one formula (`options.renderers`) or the whole game (`RhoTeX.registerRenderer`), including `Fallback` measurement | Supported |

Anything else is drawn as its source code, and a custom `Fallback` handler can draw it instead.
See [LaTeX support](docs/latex-support.md) for the full command list and [Architecture and contributing](docs/architecture-and-contributing.md) for how RhoTeX works inside.

## Install

With Rojo, add the repository to your project (for example as a git submodule in `vendor/rhotex`) and map `src` inside `ReplicatedStorage`:

```json
"ReplicatedStorage": {
  "RhoTeX": { "$path": "vendor/rhotex/src" }
}
```

Without Rojo, build a place file from a local copy of the repository:

1. Run `rokit install` (requires [Rokit](https://github.com/rojo-rbx/rokit)).
2. Run `rojo build default.project.json --output rhotex.rbxlx`.
3. Open `rhotex.rbxlx` in Roblox Studio and copy `RhoTeX` from `ReplicatedStorage` into your place's `ReplicatedStorage`.

## Quick start

Put this in a `LocalScript`:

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

Use `[[ ]]` strings so backslashes stay as typed, and omit surrounding `$` signs.
If the formula has `]]` in it or ends in `]`, as in `\left[ x \right]`, write `[=[ ... ]=]` around it instead.
Set `ZIndexBehavior = Enum.ZIndexBehavior.Sibling` on script-created `ScreenGui` containers so raised parent ZIndex values do not hide child labels.

`RhoTeX.render` returns a `View` table:

| Field | Description |
| --- | --- |
| `view.root` | The mounted `GuiObject` to position, anchor, or scale with `UIScale` |
| `view.box` | The root layout `Box` (`width`, `ascent`, `descent` in pixels) |
| `view.errors` | Parser warnings with byte positions; empty when input is valid |
| `view:unmount()` | Destroys `view.root` (safe to call more than once) |

## Examples

![The RhoTeX Studio showcase: a list of nine tabs, and six game screens with formulas in them](docs/showcase.png)

<sub>Studio showcase (<code>examples.project.json</code>): tab 3, Game Screens.</sub>

Runnable `--!strict` Luau scripts live in [`examples/`](examples/) and are checked by CI (formatting, linting, strict types under both solvers, and Rojo build):

- **Game screens**: [`GameScreens.luau`](examples/GameScreens.luau) (a damage tooltip, the price of many levels, pet odds, a quiz, a rotation matrix and a daily reward)
- **2D UI**: [`FormulaGallery.luau`](examples/FormulaGallery.luau), [`ReactiveFormulaCard.luau`](examples/ReactiveFormulaCard.luau), [`InlineBaseline.luau`](examples/InlineBaseline.luau), and two helpers: [`FitFormula.luau`](examples/FitFormula.luau) (keeps a formula inside its frame, on a phone too) and [`FormulaSlot.luau`](examples/FormulaSlot.luau) (for a formula that changes)
- **Typography and custom renderers**: [`TypographyAndRules.luau`](examples/TypographyAndRules.luau) and [`CustomFallbackRenderer.luau`](examples/CustomFallbackRenderer.luau)
- **3D world and player input**: [`WorldChalkboard.luau`](examples/WorldChalkboard.luau), [`PlayerFormulaBoardServer.luau`](examples/PlayerFormulaBoardServer.luau), and [`PlayerFormulaBoardClient.luau`](examples/PlayerFormulaBoardClient.luau)
- **Headless validation**: [`HeadlessValidation.luau`](examples/HeadlessValidation.luau) (parses and estimates layout bounds in Lune without Roblox Studio)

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
| [API reference](docs/api-reference.md) | Public functions and strict Luau types across `RhoTeX`, `MathParser`, `MathLayout`, `MathRenderer`, and `MathShapes` |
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
CI checks formatting (`stylua`), linting (`selene`), strict types (`luau-lsp` under both type solvers), unit tests (`lune`), and Rojo builds (`default`, `test`, and `examples`).
See [Architecture and contributing](docs/architecture-and-contributing.md) for running the Studio test place (`test.project.json`).

## License

MIT, see [LICENSE](LICENSE).

RhoTeX is an independent project.
It isn't affiliated with or endorsed by Roblox Corporation or the LaTeX Project.

The rho in the logo comes from a KaTeX font and the name is drawn from STIX Two Text, both under the SIL Open Font License 1.1.
