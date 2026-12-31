# LaTeX support

RhoTeX parses a clean subset of LaTeX math mode in pure Luau (`src/MathParser.luau`).
Phase 1 constructs are laid out and drawn natively; Phase 2 constructs are already parsed into AST nodes and render placeholders until Phase 2 layout lands.

## Supported commands (Phase 1)

### Basics, fractions, and scripts

- **Letters, digits, brackets, and primes:** Type directly, for example `f'(x) = 2x + 1`. ASCII letters render in italics unless inside `\mathrm` or `\text`. A typed `-` renders as the Unicode minus sign `−` (U+2212).
- **Fractions:** `\frac{a}{b}`, `\dfrac{a}{b}`, and `\tfrac{a}{b}` all produce the same fraction layout.
- **Superscripts and subscripts:** `x^2`, `a_i`, `x_i^2`, `r^{n-1}`. For a prescript before a symbol, attach it to an empty group: `{}^{14}\mathrm{C}`.

### Greek letters

- **Lowercase (italic):** `\alpha` `α`, `\beta` `β`, `\gamma` `γ`, `\delta` `δ`, `\epsilon` `ϵ`, `\varepsilon` `ε`, `\zeta` `ζ`, `\eta` `η`, `\theta` `θ`, `\vartheta` `ϑ`, `\iota` `ι`, `\kappa` `κ`, `\lambda` `λ`, `\mu` `μ`, `\nu` `ν`, `\xi` `ξ`, `\pi` `π`, `\rho` `ρ`, `\sigma` `σ`, `\tau` `τ`, `\upsilon` `υ`, `\phi` `ϕ`, `\varphi` `φ`, `\chi` `χ`, `\psi` `ψ`, `\omega` `ω`.
- **Uppercase (upright):** `\Gamma` `Γ`, `\Delta` `Δ`, `\Theta` `Θ`, `\Lambda` `Λ`, `\Xi` `Ξ`, `\Pi` `Π`, `\Sigma` `Σ`, `\Phi` `Φ`, `\Psi` `Ψ`, `\Omega` `Ω`.

### Operators, relations, arrows, and symbols

| Group | Commands |
| --- | --- |
| Binary operators | `+`, `-` (`−`), `*`, `/`, `\pm` (`±`), `\mp` (`∓`), `\times` (`×`), `\div` (`÷`), `\cdot` (`·`), `\cup` (`∪`), `\cap` (`∩`) |
| Relations | `=`, `<`, `>`, `:`, `\le` / `\leq` (`≤`), `\ge` / `\geq` (`≥`), `\ne` / `\neq` (`≠`), `\approx` (`≈`), `\equiv` (`≡`), `\sim` (`~`), `\in` (`∈`), `\notin` (`∉`), `\subset` (`⊂`), `\subseteq` (`⊆`) |
| Arrows | `\to` / `\rightarrow` (`→`), `\leftarrow` (`←`), `\Rightarrow` (`⇒`), `\Leftarrow` (`⇐`), `\Leftrightarrow` (`⇔`) |
| Miscellaneous | `\infty` (`∞`), `\partial` (`∂`), `\nabla` (`∇`), `\forall` (`∀`), `\exists` (`∃`), `\emptyset` (`∅`), `\dots` / `\ldots` (`…`), `\cdots` (`⋯`), `\degree` (`°`) |

`\sim` currently maps to ASCII `~` because the default font (Merriweather) lacks U+223C (`∼`); Guru, which Roblox also bundles, includes U+223C.

### Upright functions, text, spaces, and escaped literals

- **Built-in upright functions (`style = "op"`):** `\sin`, `\cos`, `\tan`, `\cot`, `\sec`, `\csc`, `\arcsin`, `\arccos`, `\arctan`, `\sinh`, `\cosh`, `\tanh`, `\log`, `\ln`, `\exp`, `\lim`, `\det`, `\max`, `\min`, `\gcd`, `\mod`.
  Limits on `\lim` sit beside the operator, matching LaTeX inline style.
- **Custom operator names:** `\operatorname{name}` renders `name` with `style = "op"` (spaces inside the braces are ignored).
- **Upright text vs upright math:**
  - `\text{if } x > 0` preserves spaces between words (collapsing whitespace runs to single spaces) and renders upright plain text.
  - `\mathrm{kg}` ignores spaces, groups adjacent letters, digits, and lowercase Greek letters into one upright label, and still parses math syntax inside the braces (for example `\mathrm{m/s^2}`).
- **Explicit spaces:** `~`, `\ ` (backslash followed by space), `\,`, `\:`, and `\;` each emit one space; `\quad` emits four spaces; `\qquad` emits eight spaces.
- **Escaped literals:** `\{` (`{`), `\}` (`}`), `\%` (`%`), `\_` (`_`), `\&` (`&`), `\#` (`#`), `\$` (`$`), `\|` (`‖`).

## TeX spacing and syntax rules

RhoTeX classifies atoms into TeX's eight spacing classes (`ord`, `op`, `bin`, `rel`, `open`, `close`, `punct`, `inner`) and inserts contextual gaps:

- Binary operators get surrounding space when sitting between operands (`a - b`), and collapse to ordinary symbols when leading (`-b`), trailing, or adjacent to relations, openings, closings, or punctuation.
- Inside superscripts and subscripts, wide and thin gaps collapse to zero except mandatory operator gaps (`ord`/`close`/`inner` next to `op`), keeping exponents tight.

Standard LaTeX parsing rules that often surprise newcomers:

- **Unbraced arguments take one digit or token:** `x^10` parses as `x^{1}0`, and `\frac12` parses as `\frac{1}{2}`. Use braces for multi-character arguments (`x^{10}`).
- **Whitespace and `~`:** Typed spaces, tabs, and newlines are ignored in math mode, and `~` is a space rather than a tilde. Use `~` or `\,` for spaces and `\sim` for a tilde.
- **Commas:** `,` is punctuation and adds a small following gap. Wrap it in braces to suppress the gap inside numbers: `1{,}000`.

## Phase 2 constructs (parsed; layout in progress)

The parser already builds typed AST nodes with `rawTex` preserved for these constructs.
Until Phase 2 layout lands in `src/MathLayout.luau`, `MathLayout` turns them into `Fallback` boxes showing a bracketed placeholder:

| Construct | Syntax | AST node | Current placeholder |
| --- | --- | --- | --- |
| Roots | `\sqrt{x}`, `\sqrt[n]{x}` | `Sqrt` | `[Sqrt]` |
| Stretchy delimiters | `\left...\right...` (supports `( ) [ ] . \{ \} \| \langle \rangle \lfloor \rfloor \lceil \rceil` and single symbols) | `Delim` | `[Delim]` |
| Big operators | `\sum`, `\prod`, `\int`, `\iint`, `\iiint`, `\oint`, `\bigcup`, `\bigcap` (with `_` lower and `^` upper limits) | `BigOp` | `[BigOp]` |
| Matrices | `\begin{matrix}` `pmatrix` `bmatrix` `Bmatrix` `vmatrix` `Vmatrix` `... \end{...}` | `Matrix` | `[Matrix]` |

For plain fixed-height delimiters today, write `( )` or `[ ]` directly.
Because each Phase 2 node passes its full source string in `box.payload.rawTex`, you can render any of them immediately with a custom `Fallback` handler (see [Custom renderers](custom-renderers.md)).

## Unsupported commands and environments

- **Unknown commands:** Rendered as a monospace `Fallback` box containing the command and any immediately following `{...}` brace groups as typed (for example `\binom{n}{k}`).
- **Unknown environments:** Skipped through the matching `\end{name}` (handling same-name nesting) and emitted as a `Fallback` box with `reason = "Unsupported environment: <name>"`.
- Neither Phase 2 placeholders nor unsupported commands add entries to `view.errors`.

## Broken input and `view.errors`

Malformed LaTeX never throws from `RhoTeX.render` or `MathParser.parse`.
RhoTeX draws everything it could read and records each issue with its 1-based byte position in `view.errors`:

- `{a` produces `Missing closing '}' for group at position 1`.
- `\frac{a` produces both `Missing closing '}' for group at position 6` and `Expected argument at position 8`.
- `^{14}C` draws the superscript on an empty base and records `Unexpected token '^' at position 1` (use `{}^{14}\mathrm{C}` to avoid the error).
- Exceeding `maxDepth` (default `16`) skips the over-nested group into a `Fallback` box (`reason = "Max recursion depth exceeded"`) and adds `Maximum recursion depth (16) exceeded at position <pos>` to `view.errors`.
- Exceeding `maxTokens` (default `512`) stops tokenizing and adds `Token limit (512) exceeded at position <pos>` to `view.errors`.

When input is well formed and within limits, `view.errors` is an empty table (`#view.errors == 0`).
