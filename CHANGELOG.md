# Changelog

RhoTeX follows [Semantic Versioning](https://semver.org).
Until `1.0.0`, a change that breaks the stable API raises the minor version, and a patch release only fixes.
[Versions and what is stable](docs/api-reference.md#versions-and-what-is-stable) says what the stable API is.

## 0.1.0 (2027-01-01)

The first release.

- `RhoTeX.render` draws a subset of LaTeX math with `TextLabel`, `Frame` and `Path2D`: letters, Greek letters, operators, fractions, roots, scripts, brackets, big operators with limits, matrices, `cases` and `\binom`.
- `RhoTeX.layout` reads and measures a formula without drawing it.
- `RhoTeX.registerRenderer` and `options.renderers` replace how a kind of box is drawn, for the whole game or for one formula. `RhoTeX.resolveFontFace` gives such a handler the font that was measured.
- Broken TeX never raises an error while the limits `maxDepth` and `maxTokens` are on. It is drawn as far as it could be read, and listed in `errors`.
- A command that isn't supported is drawn as its source, and isn't listed in `errors` ([the rule and its exceptions](docs/latex-support.md#broken-input-and-viewerrors)). It may be drawn properly in a later minor version, and a custom `Fallback` handler then stops receiving it. [Not supported yet](docs/latex-support.md#not-supported-yet) lists the common ones.
- Installs with Wally or pesde as `tnought/rhotex`, from a Rojo project, or as `RhoTeX.rbxm`.

### If you used RhoTeX from the repository before this release

- A `Fallback` handler no longer receives roots, brackets, big operators, matrices, or the other commands that RhoTeX now draws itself, such as `\circ`, `\implies` and `\binom`.
- A `Rule` handler now also draws the bar of a root, brackets made of straight lines, and the line under `⊆` and `⊇` when [`fonts.symbol`](docs/configuration.md#render-options) is a font of your own.
- The built-in handler for a `Rule` returns a see-through frame with the line in a second frame inside it. Code that recolored the outer frame no longer changes the line.
- A `Text` handler gets signs in several fonts. Where lines are heavier than LaTeX's, on a `SurfaceGui` or with a larger `lineThickness`, thin signs carry `payload.stroke`, which a handler of your own has to draw ([what a handler receives](docs/custom-renderers.md)).
- A sign such as `+` is a `Group` box with its labels inside. Code that reads the text of a formula from its boxes finds the sign in the group's `payload.text`, because a label can hold another character.
- A bare `$` is listed in `view.errors`, and still drawn. So is a command that isn't supported inside `\text` or `\operatorname`.
- What follows a stray `\\`, `&` or `}` is drawn too. The stray sign itself is still listed in `view.errors`.
- A typed `'` is a real superscript.
- `\lim`, `\max` and similar functions have their subscript below them in a formula of its own, which makes it taller.
- Letters are drawn in Merriweather Light and numbers in Guru, so most formulas have another size: read it from `view.box`.
- Greek letters and signs such as `∈` no longer follow `fonts.italic` and `fonts.normal`. To draw them in a font of your own, set `fonts.symbol`.
- Lower-case Greek letters slant, and each sign is drawn in the font that comes closest to LaTeX ([which font draws each sign](docs/configuration.md#which-font-draws-each-sign)). A player's device downloads the fonts that don't come with Roblox once, when a formula first needs them.
- Fraction bars and root signs are as thin as in LaTeX. The option `lineThickness` makes them heavier, and a formula on a `SurfaceGui` gets heavier ones without it.
- A misspelled kind in `RhoTeX.registerRenderer` raises an error, and so does `"SliceGlyph"`, which is no longer a kind.
- The option `renderers` holds handlers for one formula.
- A matrix without its `\end` is listed in `view.errors`, and ends where the group around it does.
- `default.project.json` builds the module alone (`RhoTeX.rbxm`), no longer a place with `RhoTeX` in `ReplicatedStorage`.
