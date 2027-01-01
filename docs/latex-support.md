# LaTeX support

RhoTeX parses a clean subset of LaTeX math mode in pure Luau (`src/MathParser.luau`).
Phase 1 constructs are laid out and drawn natively; Phase 2 constructs are already parsed into AST nodes and render placeholders until Phase 2 layout lands.

## Supported commands (Phase 1)

### Basics, fractions, and scripts

- **Letters, digits, brackets, and primes:** Type directly, for example `f'(x) = 2x + 1`. ASCII letters render in italics unless inside `\mathrm` or `\text`. A typed `-` renders as the Unicode minus sign `−` (U+2212).
- **Fractions:** `\frac{a}{b}`, `\dfrac{a}{b}`, `\tfrac{a}{b}`, and `\cfrac{a}{b}` all produce the same fraction layout.
- **Roots:** `\sqrt{x}` and `\sqrt[3]{x}`. The sign grows with what is under it, and the index sits on its hook.
- **Superscripts and subscripts:** `x^2`, `a_i`, `x_i^2`, `r^{n-1}`. For a prescript before a symbol, attach it to an empty group: `{}^{14}\mathrm{C}`.

### Greek letters

Greek letters are drawn in `fonts.symbol`, whose default (Guru) has no italic, so all of them stand upright.

- **Lowercase:** `\alpha` `α`, `\beta` `β`, `\gamma` `γ`, `\delta` `δ`, `\epsilon` `ϵ`, `\varepsilon` `ε`, `\zeta` `ζ`, `\eta` `η`, `\theta` `θ`, `\vartheta` `ϑ`, `\iota` `ι`, `\kappa` `κ`, `\lambda` `λ`, `\mu` `μ`, `\nu` `ν`, `\xi` `ξ`, `\pi` `π`, `\rho` `ρ`, `\sigma` `σ`, `\tau` `τ`, `\upsilon` `υ`, `\phi` `ϕ`, `\varphi` `φ`, `\chi` `χ`, `\psi` `ψ`, `\omega` `ω`.
- **Uppercase:** `\Gamma` `Γ`, `\Delta` `Δ`, `\Theta` `Θ`, `\Lambda` `Λ`, `\Xi` `Ξ`, `\Pi` `Π`, `\Sigma` `Σ`, `\Phi` `Φ`, `\Psi` `Ψ`, `\Omega` `Ω`.

### Operators, relations, arrows, and symbols

| Group | Commands |
| --- | --- |
| Binary operators | `+`, `-` (`−`), `*`, `/`, `\pm` (`±`), `\mp` (`∓`), `\times` (`×`), `\div` (`÷`), `\cdot` (`·`), `\circ` (`∘`), `\ast` (`∗`), `\bullet` (`•`), `\cup` (`∪`), `\cap` (`∩`), `\setminus` (`∖`), `\land` / `\wedge` (`∧`), `\lor` / `\vee` (`∨`) |
| Relations | `=`, `<`, `>`, `:`, `\le` / `\leq` (`≤`), `\ge` / `\geq` (`≥`), `\ll` (`≪`), `\gg` (`≫`), `\ne` / `\neq` (`≠`), `\approx` (`≈`), `\equiv` (`≡`), `\sim` (`∼`), `\simeq` (`≃`), `\cong` (`≅`), `\propto` (`∝`), `\in` (`∈`), `\notin` (`∉`), `\ni` (`∋`), `\subset` (`⊂`), `\subseteq` (`⊆`), `\supset` (`⊃`), `\supseteq` (`⊇`), `\mid` (`∣`), `\parallel` (`∥`), `\perp` (`⊥`), `\therefore` (`∴`), `\because` (`∵`) |
| Arrows | `\to` / `\rightarrow` (`→`), `\leftarrow` (`←`), `\leftrightarrow` (`↔`), `\uparrow` (`↑`), `\downarrow` (`↓`), `\Rightarrow` / `\implies` (`⇒`), `\Leftarrow` (`⇐`), `\Leftrightarrow` / `\iff` (`⇔`) |
| Miscellaneous | `\infty` (`∞`), `\partial` (`∂`), `\nabla` (`∇`), `\forall` (`∀`), `\exists` (`∃`), `\emptyset` / `\varnothing` (`∅`), `\neg` / `\lnot` (`¬`), `\angle` (`∠`), `\triangle` (`△`), `\hbar` (`ℏ`), `\ell` (`ℓ`), `\dots` / `\ldots` (`…`), `\cdots` (`⋯`), `\vdots` (`⋮`), `\ddots` (`⋱`), `\degree` (`°`), and `\prime` (`′`) for a superscript, as in `f^{\prime}` |

### Upright functions, text, spaces, and escaped literals

- **Built-in upright functions (`style = "op"`):** `\sin`, `\cos`, `\tan`, `\cot`, `\sec`, `\csc`, `\arcsin`, `\arccos`, `\arctan`, `\sinh`, `\cosh`, `\tanh`, `\log`, `\ln`, `\exp`, `\lim`, `\limsup`, `\liminf`, `\det`, `\max`, `\min`, `\sup`, `\inf`, `\gcd`, `\Pr`, `\arg`, `\deg`, `\dim`, `\hom`, `\ker`, and `\mod` / `\bmod`.
- **Custom operator names:** `\operatorname{name}` renders `name` with `style = "op"` (spaces inside the braces are ignored). `\operatorname*{name}` takes its subscript below it, like `\lim`.
- **Upright text vs upright math:**
  - `\text{if } x > 0` preserves spaces between words (collapsing whitespace runs to single spaces) and renders upright plain text.
  - `\mathrm{kg}` ignores spaces, draws adjacent letters, digits, and lowercase Greek letters as one upright word, and still parses math syntax inside the braces (for example `\mathrm{m/s^2}`).
  - Numbers and Greek letters have a font of their own, so a word that mixes them is made of several labels: `CO2` is `CO` and `2`.
- **Explicit spaces:** `~`, `\ ` (backslash followed by space), `\,`, `\:`, and `\;` each emit one space; `\quad` is five spaces, which is one em in the default font, and `\qquad` is ten.
  `\!`, a negative space in LaTeX, is read and has no effect.
- **Escaped literals:** `\{` / `\lbrace` (`{`), `\}` / `\rbrace` (`}`), `\lbrack` (`[`), `\rbrack` (`]`), `\vert` (`|`), `\%` (`%`), `\_` (`_`), `\&` (`&`), `\#` (`#`), `\$` (`$`), `\|` / `\Vert` (`‖`).

### Brackets

- **As tall as what they hold:** `\left( \frac{a}{b} \right)`. The two sides can differ, and a dot leaves one out: `\left. \frac{a}{b} \right|`.
- **With a divider of the same height:** `\left\{ x \middle| \frac{a}{b} \right\}`.
- **A fixed larger size:** `\big(`, `\Big(`, `\bigg(` and `\Bigg(` are 1.2, 1.8, 2.4 and 3 times as tall as a bracket in the text. Add `l`, `r` or `m` for the spacing of an opening bracket, a closing one or a relation, as in `\bigl(`, `\bigr)` and `\bigm|`.
- **Which ones:** `(`, `)`, `[`, `]`, `/`, `|`, `\|`, `\{`, `\}`, `\langle`, `\rangle`, `\lfloor`, `\rfloor`, `\lceil`, `\rceil`, `\lvert`, `\rvert`, `\lVert` and `\rVert`. After `\left`, `\middle`, `\right` and `\big`, `<` and `>` mean `\langle` and `\rangle`.
- `\langle`, `\lfloor`, `\lceil` and their partners also work on their own, at the size of the text. So do the characters `⟨ ⟩ ⌊ ⌋ ⌈ ⌉`.

### Big operators and limits

`\sum`, `\prod`, `\int`, `\iint`, `\iiint`, `\oint`, `\bigcup` and `\bigcap`, or the characters `∑ ∏ ∫ ∬ ∭ ∮ ⋃ ⋂` typed directly.

- **Where limits go:** above and below the operator in a formula of its own, as in `\sum_{i=1}^{n} i`, and beside it inside fractions, matrices and scripts. Integrals have them beside the sign everywhere.
- **Functions that take a subscript below them,** by the same rule: `\lim`, `\limsup`, `\liminf`, `\max`, `\min`, `\sup`, `\inf`, `\det`, `\gcd`, `\Pr` and `\operatorname*{name}`.
- **Choosing yourself:** `\limits` or `\nolimits` right after an operator, as in `\int\limits_a^b`. `\displaystyle` and `\textstyle` choose for the rest of their group.
- **A power of a whole sum:** braces end an operator, so the 2 in `{\sum_i x_i}^2` isn't one of its limits.
- **Size limit:** Roblox draws text up to 100 pixels tall. So in a formula of its own, `\sum` and `\prod` stop growing at `fontSize = 53`, and integrals, `\bigcup` and `\bigcap` at `42`.

## TeX spacing and syntax rules

RhoTeX classifies atoms into TeX's eight spacing classes (`ord`, `op`, `bin`, `rel`, `open`, `close`, `punct`, `inner`) and inserts contextual gaps:

- Binary operators get surrounding space when sitting between operands (`a - b`), and collapse to ordinary symbols when leading (`-b`), trailing, or adjacent to relations, openings, closings, or punctuation.
- Inside superscripts and subscripts, wide and thin gaps collapse to zero except mandatory operator gaps (`ord`/`close`/`inner` next to `op`), keeping exponents tight.

Standard LaTeX parsing rules that often surprise newcomers:

| Intent | Pitfall | Write instead | Why |
| --- | --- | --- | --- |
| Multi-digit exponent | `x^10` | `x^{10}` | Unbraced arguments take one token (`x^10` parses as `x^{1}0`; `\frac12` parses as `\frac{1}{2}`). |
| Thousands separator | `1,000` | `1{,}000` | `,` is punctuation and adds a small trailing gap unless wrapped in braces. |
| Prescript before a symbol | `^{14}\mathrm{C}` | `{}^{14}\mathrm{C}` | A bare leading `^` still draws, but appends `Unexpected token '^'` to `view.errors`. |
| Tilde vs space | `a ~ b` | `a \sim b` | Typed spaces are ignored in math mode and `~` emits a space; use `\sim` for a tilde relation. |

## Formula showcase

These are the exact Phase 1 LaTeX strings behind the six formulas in `docs/example.png` (runnable in [`examples/FormulaGallery.luau`](../examples/FormulaGallery.luau)):

| Formula | LaTeX source |
| --- | --- |
| Universal gravitation | `F = G\frac{m_1 m_2}{r^2}` |
| Definition of the derivative | `f'(x) = \lim_{h \to 0}\frac{f(x + h) - f(x)}{h}` |
| Pythagorean identity | `\sin^2\theta + \cos^2\theta = 1` |
| Golden ratio continued fraction | `\phi = 1 + \frac{1}{1 + \frac{1}{1 + \cdots}}` |
| Geometric sequence | `a_n = a_1 r^{n-1}` |
| Set inclusion | `A \cap B \subseteq A \cup B` |

Game-UI examples using upright labels (`\mathrm`), units, and `\text`:

| Use case | LaTeX source |
| --- | --- |
| XP progression curve | `\mathrm{XP}_n = 100 \cdot n^{1.5}` |
| Armor damage reduction | `D_{\mathrm{net}} = D_{\mathrm{raw}} \cdot \frac{100}{100 + A}` |
| Piecewise bonus condition | `B(k) = \frac{k}{k + 10}\quad \text{if } k > 0` |
| Velocity with SI units | `v = \frac{\Delta x}{\Delta t}\;\mathrm{m/s}` |

## Phase 2 constructs (parsed; layout in progress)

The parser already builds typed AST nodes with `rawTex` preserved for these constructs.
Until Phase 2 layout lands in `src/MathLayout.luau`, `MathLayout` turns them into `Fallback` boxes showing a bracketed placeholder:

| Construct | Syntax | AST node | Current placeholder |
| --- | --- | --- | --- |
| Matrices | `\begin{matrix}` `pmatrix` `bmatrix` `Bmatrix` `vmatrix` `Vmatrix` `... \end{...}` | `Matrix` | `[Matrix]` |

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
