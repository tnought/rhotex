# RhoTeX documentation

Documentation for RhoTeX, a strict-Luau LaTeX math renderer built with standard Roblox UI objects.

## Guides

- [Getting started](getting-started.md) — Installation, first formula, containers, client vs server behavior, scaling, and baseline alignment.
- [Examples](examples.md) — Runnable `--!strict` scripts in [`examples/`](../examples/), cookbook recipes, and the interactive Roblox Studio showcase (`examples.project.json`).
- [LaTeX support](latex-support.md) — Full command and symbol catalog, TeX spacing rules, fallback behavior, and `view.errors`.
- [Configuration](configuration.md) — Every render option, `FontSpec` and Creator Store fonts, fonts for digits and symbols, and custom text measurement.
- [Custom renderers](custom-renderers.md) — Overriding box handlers for one formula (`options.renderers`) or the whole game (`RhoTeX.registerRenderer`), `box.payload` fields, the `\coin` example, and plugging in an `EditableImage` renderer.
- [Player input safety](player-input-safety.md) — Roblox text filtering, 60-second rate limits, temporary-limit rules, and a complete server-side filtering script.

## Reference and development

- [API reference](api-reference.md) — The functions and exported strict-Luau types of `RhoTeX`, what is stable across versions, and the internal modules behind it (`MathParser`, `MathLayout`, `MathRenderer`, `MathShapes`, `MathSigns`).
- [Architecture and contributing](architecture-and-contributing.md) — Three-layer pipeline (`MathParser -> MathLayout -> MathRenderer`), how each kind of node is drawn, running tests in Lune and Studio, and CI checks.
