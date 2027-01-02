# Architecture and contributing

RhoTeX is organized as three decoupled layers so parsing and layout stay testable outside Roblox Studio and custom renderers can plug in cleanly.

## Three-layer pipeline

```text
TeX string
  └─> MathParser.parse      (pure Luau; zero Roblox globals)
        └─> AstNode tree + errors
              └─> MathLayout.layout     (coordinate-space boxes + injectable measureText)
                    └─> Box tree (x, y, width, ascent, descent)
                          └─> MathRenderer.render   (copy-on-write handler registry)
                                └─> GuiObject tree
```

- **`src/MathParser.luau` (Layer 1):** Tokenizer and recursive-descent parser. Produces `AstNode` values and collects non-fatal errors with byte positions. Uses only standard Luau and `utf8` so it runs identically in Studio, Lune, and standalone Luau.
- **`src/MathLayout.luau` (Layer 2):** Converts AST nodes into pixel-space `Box` trees using TeX atom spacing classes, fraction/script scaling rules, and cached `TextService:GetTextBoundsAsync()` measurements (or an injected `measureText` mock in tests).
- **`src/MathShapes.luau` (part of Layer 2):** Outlines of root signs and tall brackets, as `Path2D` points in pixels. Pure geometry.
- **`src/MathSigns.luau` (part of Layer 2):** Which font draws each sign, how large, and where. Pure data.
- **`src/MathRenderer.luau` (Layer 3):** Maps each `Box` kind through a handler registry (`Text`, `Rule`, `Group`, `Path`, `Fallback`) to Roblox `GuiObject` instances and stamps `Position` and `Size` from layout coordinates. Enlarges signs above 100 pixels with a `UIScale`, because Roblox draws no larger text. Keeps every line at least a pixel thick, and makes up for `Path2D` lines coming out thinner on a screen, and a pixel wider in the 3D world, than asked.
- **`src/init.luau` (Public facade):** Exposes `RhoTeX.render`, `RhoTeX.layout`, `RhoTeX.registerRenderer`, `RhoTeX.resolveFontFace`, and the public type re-exports.

### Why standard UI objects first (Option A)

RhoTeX uses standard Roblox UI (`TextLabel`, `Frame`, and `Path2D`) rather than `EditableImage` or an external LuaTeX renderer:

- Keeps formulas crisp across DPIs without `EditableImage` memory budgets or toggling **Enable Mesh / Image APIs**.
- Keeps player-input compliance on standard `TextService:FilterStringAsync()` rules rather than triggering unmoderated 2D drawing content restrictions.
- Preserves the `Fallback` + `registerRenderer` seam so optional `EditableImage` or pre-rendered asset renderers (Option B) can plug in without altering callers.

## How each kind of node is drawn

`layoutNode` in `src/MathLayout.luau` has one rule for each kind of node:

- **Roots:** two lines from `MathShapes.root`, the sign and its heavier stroke, and a rule as the bar.
- **Brackets:** the font's own bracket if what it holds is no taller than a line of text. Above that, rules for the straight ones and an outline from `MathShapes.bracket` for the others. `⟨ ⟩ ⌊ ⌋ ⌈ ⌉` are always shapes, because Roblox finds no font for them.
- **Signs:** one or more labels, whose font, size and place are in `MathSigns.signs`. If the caller gives a `normal` or `symbol` font, signs are text in that font instead.
- **Big operators:** the same with `MathSigns.operators`. `\iint` and `\iiint` are several `∫`, and `\oint` is one with a ring from Guru.
- **Matrices:** a grid whose rows share a baseline, in the same brackets.
- **Primes:** the `'` of `fonts.italic`, about as large as the text, so that they lean like the letters.
- **Signs that many fonts lack** (`⋯`, `⋮`, `⋱`, `⊆`, `⊇`, `≪` and `≫`) are put together from ones they do have, if the caller gives the font. `⋮` and `⋱` always are.

To add a kind of node, give it a type and a parsing rule in `MathParser`, a rule in `layoutNode`, and a formula in the list `everything` in `tests/MathLayout.spec.luau`, which checks it at seven text sizes from 1 to 100.

To add a symbol:

1. Give `MathParser` its command in `GREEK_AND_SYMBOLS`.
2. Add a row to `MathSigns` with the font that draws it most like LaTeX. The row says how large the label is, where the middle of the ink is in it, and how much room the sign takes. Its group says whether the sign is level with fraction bars, stands on the line, or is as heavy as a letter.
3. Add the sign to the list of the font that draws it inside a word, in `MathLayout`: `SYMBOLS` for Guru, or `SERIF_SIGNS` for Merriweather.
4. If the sign needs gaps around it, as `+` and `=` do, give it its class in `GLYPH_CLASSES` in `MathLayout`, and add it to the list of signs with the same gaps in `tests/MathLayout.spec.luau`. No spec notices if you forget both.
5. Add a row to `signFacts` in `tests/MathLayout.spec.luau`, with the sides of its ink in LaTeX and in the font. The spec checks the other row with it, and fails for a sign that has none.

Look into the font file first to see that the sign is there: the specs only know the lists, and Roblox draws a missing sign in another font without a warning.
Take the numbers of a row from the file too, and then look at the sign in Studio at several sizes.

## Toolchain and local testing

The project pins its tools in `rokit.toml`:

- `rojo` (`7.7.1`)
- `lune` (`0.11.0`)
- `luau-lsp` (`1.69.0`)
- `selene` (`0.32.0`)
- `stylua` (`2.5.2`)
- `wally` (`0.3.2`)

Install all pinned tools and run the headless test suite:

```sh
rokit install
lune run scripts/test
```

Filter specs by passing any substring of a spec filename:

```sh
lune run scripts/test MathLayout
```

The test runner (`scripts/test.luau`) discovers every `tests/*.spec.luau` file (`MathParser.spec.luau`, `MathLayout.spec.luau`, `MathRenderer.spec.luau`, `Examples.spec.luau`, `PlayerFormulas.spec.luau`), loads each spec in an isolated module graph with Roblox's `@self/` / `./` / `../` require rules and Lune's Roblox datatype globals, and exits non-zero on any failure.

### Running tests and examples in Roblox Studio

Real client font measurement and UI rendering must still be verified in Studio:

1. Build the test place with `rojo build test.project.json --output rhotex-tests.rbxl` (`test.project.json` mounts `src`, `tests` and `examples` side by side under `ReplicatedStorage.RhoTeXDev`).
2. Open `rhotex-tests.rbxl` in Roblox Studio.
3. `require` any `*.spec` ModuleScript from a script or the Command Bar; it runs immediately and returns `{ passed = ..., failed = ... }`.

To run every runnable example interactively in Studio (including the 3D `SurfaceGui` chalkboard and `BillboardGui` overhead tag), build `examples.project.json`:

```sh
rojo build examples.project.json --output rhotex-examples.rbxlx
```

## CI checks

Every push to `main` and pull request runs `.github/workflows/ci.yml`:

1. **Format:** `stylua --check src tests scripts examples`
2. **Lint:** `selene src tests examples`
3. **Strict types (new solver):** `luau-lsp analyze --platform roblox --definitions:@roblox=globalTypes.d.luau --base-luaurc .luaurc --flag:LuauSolverV2=true src tests examples`
4. **Strict types (old solver):** `luau-lsp analyze --platform roblox --definitions:@roblox=globalTypes.d.luau --base-luaurc .luaurc --flag:LuauSolverV2=false src tests examples`
5. **Unit tests:** `lune run scripts/test`
6. **Rojo builds:** `rojo build default.project.json --output build/RhoTeX.rbxm`, `rojo build test.project.json --output build/rhotex-tests.rbxl`, and `rojo build examples.project.json --output build/rhotex-examples.rbxl`
7. **Package:** `wally manifest-to-json > build/package-manifest.json`, `wally package --list > build/package-files.txt`, `lune run scripts/pesde-package <commit>` and `lune run scripts/check-package`. They fail if `wally.toml` names another package, realm, license or registry, is private, lists a dependency, or has a version that isn't three numbers, if the README or [Getting started](getting-started.md) installs another minor version or a newer patch, if `CHANGELOG.md` has no heading for the version in `wally.toml`, if Wally would pack anything but `src` and the four files beside it, if `pesde.toml` disagrees with `wally.toml`, is private, names another index, or adds a dependency or a file, if a link in the README for pesde doesn't lead to a full address, or if `build/RhoTeX.rbxm` isn't one `ModuleScript` with the other modules of `src` in it.

## Publishing a version

Neither registry takes a version back, so publish only from a commit that passes every check, with no other changes in the folder: both registries get the files as they are on disk.

1. Set the version in `wally.toml` and `pesde.toml`, give it a dated heading in `CHANGELOG.md`, and commit.
2. Push the commit to `main` and wait for CI. The README that pesde shows links to this commit, so it must stay on GitHub.
3. Wally: `wally login` once, then `wally publish`.
4. [pesde](https://docs.pesde.dev/installation/), which `rokit.toml` doesn't install: `lune run scripts/pesde-package $(git rev-parse HEAD)` builds its copy in `build/pesde`. In that folder, run `pesde auth login` once, then `pesde install` and `pesde publish`.

## Contributing guidelines

- Keep `--!strict` at the top of every `.luau` file and ensure both Luau type solvers pass with zero diagnostics.
- Keep `src/MathParser.luau` free of Roblox `Instance` and `game` globals.
- Keep all code clean-room under MIT (do not copy GPL LuaTeX or TeX Live source).
- Update `docs/latex-support.md`, `docs/api-reference.md`, and the table under "What it draws" in `README.md` whenever a construct or a public type changes.
