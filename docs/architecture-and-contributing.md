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
- **`src/MathRenderer.luau` (Layer 3):** Maps each `Box` kind through a handler registry (`Text`, `Rule`, `Group`, `Fallback`) to Roblox `GuiObject` instances and stamps `Position` and `Size` from layout coordinates.
- **`src/init.luau` (Public facade):** Exposes `RhoTeX.render`, `RhoTeX.registerRenderer`, and the public type re-exports.

### Why standard UI objects first (Option A)

Phase 1 and Phase 2 target standard Roblox UI (`TextLabel`, `Frame`, and for Phase 2 `Path2D` or 9-sliced `ImageLabel`) rather than `EditableImage` or an external LuaTeX renderer:

- Keeps formulas crisp across DPIs without `EditableImage` memory budgets or toggling **Enable Mesh / Image APIs**.
- Keeps player-input compliance on standard `TextService:FilterStringAsync()` rules rather than triggering unmoderated 2D drawing content restrictions.
- Preserves the `Fallback` + `registerRenderer` seam so optional `EditableImage` or pre-rendered asset renderers (Option B) can plug in without altering callers.

## Phase 2 (`Slice 2`) architecture and extension points

Phase 2 implements native layout and drawing for the four AST node kinds that `MathParser` already parses and currently route to placeholders at the end of `layoutNode` in `src/MathLayout.luau`:

1. **`Sqrt` (`\sqrt{x}`, `\sqrt[n]{x}`):** Radical vinculum and surd shape.
2. **`Delim` (`\left...\right`):** Stretchy brackets, parentheses, braces, bars, angle/floor/ceiling delimiters.
3. **`BigOp` (`\sum`, `\prod`, `\int`, `\iint`, `\iiint`, `\oint`, `\bigcup`, `\bigcap`):** Scaled operator with attached `lower`/`upper` limits.
4. **`Matrix` (`matrix`, `pmatrix`, `bmatrix`, `Bmatrix`, `vmatrix`, `Vmatrix`):** Grid cell alignment with optional outer delimiters.

Key hooks already reserved in the codebase:

- **Dispatch point:** The bottom of `layoutNode` in `src/MathLayout.luau` currently turns `Sqrt`, `Delim`, `BigOp`, and `Matrix` into `Fallback` boxes. Phase 2 layout rules slot directly into `layoutNode` ahead of that fallback branch.
- **Reserved `BoxKind` variants:** `MathLayout.BoxKind` already defines `"Path"` and `"SliceGlyph"` alongside `"Group" | "Text" | "Rule" | "Fallback"`, so new render handlers can be added to `MathRenderer` without breaking downstream type annotations.
- **Missing Roblox glyphs:** Roblox's automatic font fallback lacks glyphs for `∼`, `⋃`, `⋂`, `⟨`, `⟩`, `⌊`, `⌋`, `⌈`, and `⌉`, so those require shape drawing or explicit font selection (`∼` is bundled only in Guru, and `⟨ ⟩` only in Montserrat, Nunito, and Oswald, none of which Roblox falls back to automatically; the other six are in no bundled Studio font). Phase 2 prefers `Path2D` first over 9-sliced `ImageLabel` assets so the package stays asset-upload-free whenever possible.
- **Open typography choice:** Merriweather's old-style digits (`3 4 5 7 9`) are still under review (options: keep Merriweather, mix `Guru` digits with Merriweather letters, or switch default fonts to Source Sans Pro).

## Toolchain and local testing

The project pins its tools in `rokit.toml`:

- `rojo` (`7.7.1`)
- `lune` (`0.11.0`)
- `luau-lsp` (`1.69.0`)
- `selene` (`0.32.0`)
- `stylua` (`2.5.2`)

Install all pinned tools and run the headless test suite:

```sh
rokit install
lune run scripts/test
```

Filter specs by passing any substring of a spec filename:

```sh
lune run scripts/test MathLayout
```

The test runner (`scripts/test.luau`) discovers every `tests/*.spec.luau` file (`MathParser.spec.luau`, `MathLayout.spec.luau`, `MathRenderer.spec.luau`), loads each spec in an isolated module graph with Roblox's `@self/` / `./` / `../` require rules and Lune's Roblox datatype globals, and exits non-zero on any failure.

### Running tests and examples in Roblox Studio

Real client font measurement and UI rendering must still be verified in Studio:

1. Build the test place with `rojo build test.project.json --output rhotex-tests.rbxl` (`test.project.json` mounts `src` and `tests` side by side under `ReplicatedStorage.RhoTeXDev`).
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
6. **Rojo builds:** `rojo build default.project.json --output build/rhotex.rbxl`, `rojo build test.project.json --output build/rhotex-tests.rbxl`, and `rojo build examples.project.json --output build/rhotex-examples.rbxl`

## Contributing guidelines

- Keep `--!strict` at the top of every `.luau` file and ensure both Luau type solvers pass with zero diagnostics.
- Keep `src/MathParser.luau` free of Roblox `Instance` and `game` globals.
- Keep all code clean-room under MIT (do not copy GPL LuaTeX or TeX Live source).
- Update `docs/latex-support.md`, `docs/api-reference.md`, and the status table in `README.md` whenever a Phase 2 construct or public type changes.
