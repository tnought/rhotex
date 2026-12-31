# RhoTeX documentation

Documentation for RhoTeX, a strict-Luau LaTeX math renderer built with standard Roblox UI objects.

## Guides

- [Getting started](getting-started.md) — Installation, first formula, containers, client vs server behavior, scaling, and baseline alignment.
- [Examples](examples.md) — Runnable `--!strict` scripts in [`examples/`](../examples/), cookbook recipes, and the interactive Roblox Studio showcase (`examples.project.json`).
- [LaTeX support](latex-support.md) — Full command and symbol catalog, TeX spacing rules, Phase 2 construct status, fallback behavior, and `view.errors`.
- [Configuration](configuration.md) — Every render option, `FontSpec` and Creator Store fonts, full-height digit alternatives to Merriweather, and custom text measurement.
- [Custom renderers](custom-renderers.md) — Overriding box handlers with `RhoTeX.registerRenderer`, `box.payload` fields, the `\coin` example, and plugging in an `EditableImage` renderer.
- [Player input safety](player-input-safety.md) — Roblox text filtering, 60-second rate limits, temporary-limit rules, and a complete server-side filtering script.

## Reference and development

- [API reference](api-reference.md) — Complete public functions and exported strict-Luau types for `RhoTeX`, `MathParser`, `MathLayout`, and `MathRenderer`.
- [Architecture and contributing](architecture-and-contributing.md) — Three-layer pipeline (`MathParser -> MathLayout -> MathRenderer`), Phase 2 (`Slice 2`) extension points, running tests in Lune and Studio, and CI checks.
