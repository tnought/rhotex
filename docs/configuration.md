# Configuration

Pass an options table as the third argument to `RhoTeX.render(container, tex, options)`.
Every field is optional.
Numeric options that are omitted or `NaN` fall back to their defaults.

## Render options

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `fontSize` | `number?` | `24` | Base text size in pixels, rounded and clamped to `1–100` (Roblox draws text up to 100 px). |
| `color` | `Color3?` | `Color3.new(0, 0, 0)` | Color for glyphs, fallback text, and fraction bars. |
| `fonts` | `table?` | Merriweather (`normal`, `italic`, `op`) and Roboto Mono (`mono`) | Partial table overriding any of `normal`, `italic`, `op`, or `mono` with a `FontSpec`. Omitted entries keep their defaults. |
| `minFontSize` | `number?` | `8` | Minimum pixel size for scripts and nested fractions, rounded and clamped to `1–100`. |
| `fracScale` | `number?` | `0.85` | Numerator and denominator size relative to the surrounding text size. |
| `scriptScale` | `number?` | `0.7` | Superscript and subscript size relative to the base text size. |
| `ascentRatio` | `number?` | `0.78` | Baseline position measured from the top of a glyph box as a share of glyph height. |
| `mathAxisRatio` | `number?` | `0.25` | Fraction bar height above the baseline as a share of the current text size. |
| `maxDepth` | `number?` | `16` | Maximum nesting depth across braces, fractions, scripts, roots, `\left...\right`, matrices, and `\mathrm`. Deeper groups render as `Fallback` source text and append an error to `view.errors`. |
| `maxTokens` | `number?` | `512` | Maximum tokens read from the source (each letter, number, command, brace, operator, or symbol counts as one). Remaining input is skipped and reported in `view.errors`. |
| `measureText` | `MeasureFn?` | Built-in cached `TextService` measurer | Custom text measurement callback `(text, font, fontSize) -> { width, height }`. |
| `measureFallback` | `MeasureFallbackFn?` | Registered `Fallback` measurer, if any | Per-call size override `(rawTex, fontSize) -> { width, ascent, descent }?` for `Fallback` boxes. Takes precedence over a measurer passed to `RhoTeX.registerRenderer`. |

## Font specs and Creator Store fonts

Each entry in `options.fonts` is a `FontSpec` table:

```luau
export type FontSpec = {
	family: string,
	weight: Enum.FontWeight?,
	style: Enum.FontStyle?,
	fontFace: Font?,
}
```

- `normal` is used for digits, operators, relations, `\text`, `\mathrm`, and uppercase Greek letters.
- `italic` is used for ASCII variables and lowercase Greek letters.
- `op` is used for upright function names (`\sin`, `\lim`, `\operatorname{...}`).
- `mono` is used for `Fallback` placeholders and unsupported raw TeX.
- When `fontFace` is provided, `MathLayout.resolveFontFace` returns it directly and ignores `family`, `weight`, and `style`. Use `fontFace = Font.fromId(...)` to pass Creator Store fonts (keep `family` set to a string to satisfy `--!strict`, for example `family = ""`).

## Choosing fonts for digits and symbols

Roblox's built-in **Merriweather** uses old-style figures, so `3`, `4`, `5`, `7`, and `9` dip below the baseline.
Roblox exposes no OpenType lining-figure toggle to change that.

**Source Sans Pro** and **Roboto** provide full-height lining digits and align cleanly with the default `ascentRatio` (`0.78`) and `mathAxisRatio` (`0.25`):

```luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RhoTeX = require(ReplicatedStorage.RhoTeX)

local function renderSpeedOfLight(container: Instance)
	local family = "rbxasset://fonts/families/SourceSansPro.json"

	return RhoTeX.render(container, [[c = 299{,}792{,}458]], {
		fonts = {
			normal = { family = family },
			italic = { family = family, style = Enum.FontStyle.Italic },
			op = { family = family },
		},
	})
end
```

Note on `\sim`: Merriweather lacks U+223C (`∼`), so the parser maps `\sim` to ASCII `~`.
Among Roblox's bundled fonts, Guru includes U+223C (relevant if Phase 2 introduces font-specific glyph mapping).

## Text measurement and caching

By default, `MathLayout` measures unique `(font, fontSize, text)` combinations via `TextService:GetTextBoundsAsync()` (`GetTextBoundsParams` with `Width = 0`, `RichText = false`) and caches up to `4096` entries.
When the cache reaches `4096` entries, it clears itself automatically.

- **Manual cache clearing:** Call `MathLayout.clearCache()` from `ReplicatedStorage.RhoTeX.MathLayout` if you need to flush cached metrics manually.
- **Custom cached measurer:** Wrap any custom `RawMeasureFn` with `MathLayout.newCachedMeasure(rawMeasure)` to get a `(MeasureFn, () -> ())` pair sharing the same `4096`-entry cache and fallback width estimate.
- **Bypassing measurement:** Pass a lightweight `measureText` function (for example returning `{ width = 0, height = 0 }`) when you only need to inspect the box tree on the server, such as extracting drawn text for Roblox text filtering (see [Player input safety](player-input-safety.md)).
