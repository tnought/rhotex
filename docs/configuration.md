# Configuration

Pass an options table as the third argument to `RhoTeX.render(container, tex, options)`.
Every field is optional.
Numeric options that are omitted or `NaN` fall back to their defaults.
So do infinite ones, except that `math.huge` switches off the limits `maxDepth` and `maxTokens`.

## Render options

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `fontSize` | `number?` | `24` | Base text size in pixels, rounded and clamped to `1–100` (Roblox draws text up to 100 px). |
| `color` | `Color3?` | `Color3.new(0, 0, 0)` | Color of everything that is drawn: text, lines, and shapes such as root signs. |
| `fonts` | `RhoTeX.Fonts?` | Merriweather Light (`normal`, `italic`, `op`), Guru (`digit`, `symbol`), and Roboto Mono (`mono`) | Partial table overriding any of `normal`, `italic`, `op`, `digit`, `symbol`, or `mono` with a `FontSpec`. Omitted entries keep their defaults, except that numbers follow your `normal` font when you leave out `digit`. |
| `minFontSize` | `number?` | `8` | Minimum pixel size for scripts and nested fractions, rounded and clamped to `1–100`. |
| `fracScale` | `number?` | `0.85` | Numerator and denominator size relative to the surrounding text size. |
| `scriptScale` | `number?` | `0.7` | Superscript and subscript size relative to the base text size. |
| `ascentRatio` | `number?` | `0.78` | Baseline position measured from the top of a glyph box as a share of glyph height. |
| `mathAxisRatio` | `number?` | `0.25` | Fraction bar height above the baseline as a share of the current text size. Tall brackets, big operators, and matrices are centered on it too. |
| `maxDepth` | `number?` | `16` | Maximum nesting depth across braces, fractions, scripts, roots, `\left...\right`, matrices, and `\mathrm`. Deeper groups render as `Fallback` source text and append an error to `view.errors`. |
| `maxTokens` | `number?` | `512` | Maximum tokens read from the source (each letter, number, command, brace, operator, or symbol counts as one). Remaining input is skipped and reported in `view.errors`. |
| `measureText` | `RhoTeX.MeasureFn?` | Built-in cached `TextService` measurer | Custom text measurement callback `(text, font, fontSize) -> { width, height }`. |
| `measureFallback` | `RhoTeX.MeasureFallbackFn?` | Registered `Fallback` measurer, if any | Per-call size override `(rawTex, fontSize) -> { width, ascent, descent }?` for `Fallback` boxes. Takes precedence over a measurer passed to `RhoTeX.registerRenderer`. |
| `renderers` | `RhoTeX.Renderers?` | The handlers registered with `RhoTeX.registerRenderer`, or the built-in ones | Handlers that draw the boxes of this formula only, by kind: `Text`, `Rule`, `Path`, `Group`, `Fallback`. See [Custom renderers](custom-renderers.md). |

## Font specs and Creator Store fonts

Each entry in `options.fonts` is a `RhoTeX.FontSpec` table:

```luau
export type FontSpec = {
	family: string,
	weight: Enum.FontWeight?,
	style: Enum.FontStyle?,
	fontFace: Font?,
}
```

- `normal` draws `\text`, `\mathrm`, brackets, `+`, `=`, and the signs `− ± × ÷ · ≤ ≥ ≠ ≈ → ← ↔ ↑ ↓ ∞ ∂ ∅ ¬ ℓ … °`.
- `italic` draws the letters typed in math.
- `op` draws function names (`\sin`, `\lim`, `\operatorname{...}`).
- `digit` draws numbers. If you set `normal` but not `digit`, numbers follow your `normal` font.
- `symbol` draws Greek letters and the signs that most text fonts lack, such as `∈`, `∪`, `⇒` and `∼`.
- `mono` draws commands that RhoTeX doesn't support, as their source code.
- When `fontFace` is provided, `MathLayout.resolveFontFace` returns it directly and ignores `family`, `weight`, and `style`. Use `fontFace = Font.fromId(...)` to pass Creator Store fonts (keep `family` set to a string to satisfy `--!strict`, for example `family = ""`).

Big operators such as `\sum` and `\int` are always drawn in Guru, whatever `fonts` says, because RhoTeX places them by where the ink of that font is.

## Choosing fonts for digits and symbols

Numbers and signs are drawn in Roblox's built-in **Guru**.
Its digits are all equally wide, so a number that counts up doesn't make the formula shake.
Its `3`, `5`, `7` and `9` reach a little below the line, at most half as far as Merriweather's do.

To get the look RhoTeX had before, give it Merriweather's regular weight.
Numbers then follow your `normal` font.
This also avoids a download: the Light weight isn't shipped with Roblox (see [Getting started](getting-started.md#client-vs-server-behavior-and-yielding)).

```luau
local family = "rbxasset://fonts/families/Merriweather.json"

local merriweatherRegular: RhoTeX.Fonts = {
	normal = { family = family },
	italic = { family = family, style = Enum.FontStyle.Italic },
	op = { family = family },
}
```

**Source Sans Pro** and **Roboto** have full-height digits and fit the default `ascentRatio` (`0.78`) and `mathAxisRatio` (`0.25`):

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

### Creator Store fonts (`Font.fromId`) and custom scales

To load a Creator Store font asset, pass `fontFace = Font.fromId(...)` inside `FontSpec` (keep `family = ""` to satisfy `--!strict`) and tune `fracScale` or `scriptScale` if your UI needs tighter vertical bounds:

```luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RhoTeX = require(ReplicatedStorage.RhoTeX)

local function renderCompactFormula(container: Instance, creatorFontAssetId: number)
	local normalFace = Font.fromId(creatorFontAssetId, Enum.FontWeight.Regular, Enum.FontStyle.Normal)
	local italicFace = Font.fromId(creatorFontAssetId, Enum.FontWeight.Regular, Enum.FontStyle.Italic)

	return RhoTeX.render(container, [[D_{\mathrm{net}} = D_{\mathrm{raw}} \cdot \frac{100}{100 + A}]], {
		fontSize = 30,
		color = Color3.fromRGB(240, 244, 250),
		fracScale = 0.72,
		scriptScale = 0.62,
		fonts = {
			normal = { family = "", fontFace = normalFace },
			italic = { family = "", fontFace = italicFace },
			op = { family = "", fontFace = normalFace },
		},
	})
end
```

See [`examples/TypographyAndRules.luau`](../examples/TypographyAndRules.luau) for a live Studio comparison of the default fonts with Merriweather's digits and with Source Sans Pro, next to custom fraction bars.

## Text measurement and caching

By default, `MathLayout` measures unique `(font, fontSize, text)` combinations via `TextService:GetTextBoundsAsync()` (`GetTextBoundsParams` with `Width = 0`, `RichText = false`) and caches up to `4096` entries.
When the cache reaches `4096` entries, it clears itself automatically.

A width is cached only if RhoTeX knows that the font has every sign in the text: plain ASCII in any font, and its own signs in Merriweather and Guru.
Anything else, such as an `é` or a `×` in Source Sans Pro, is measured again for each formula.
The reason is that Roblox draws a sign the font lacks in another font, and gives a wrong width until that one has loaded.
So the first formula with a word in Thai or Hindi, for example, can have wrong gaps, and it's right the next time it's drawn.

- **Manual cache clearing:** Call `MathLayout.clearCache()` from `ReplicatedStorage.RhoTeX.MathLayout` if you need to flush cached metrics manually.
- **Custom cached measurer:** Wrap any custom `RawMeasureFn` with `MathLayout.newCachedMeasure(rawMeasure, mayChange)` to get a `(MeasureFn, () -> ())` pair with the same `4096`-entry limit and fallback width estimate. `mayChange(text, font)` is optional: a width for which it returns `true` is used once and measured again next time.
- **Bypassing measurement:** Pass a lightweight `measureText` function (for example returning `{ width = 0, height = 0 }`) when you only need to inspect the box tree on the server, such as extracting drawn text for Roblox text filtering (see [Player input safety](player-input-safety.md)).
