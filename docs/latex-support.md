# LaTeX support

RhoTeX parses a clean subset of LaTeX math mode in pure Luau (`src/MathParser.luau`).
It lays out and draws every command listed here, and shows [any other command](#unsupported-commands-and-environments) as its source code.

## Supported commands

### Basics, fractions, and scripts

- **Letters, digits, brackets, and primes:** Type directly, for example `f'(x) = 2x + 1`. As in LaTeX, a typed `'` is the superscript `^{\prime}`, so `f'_1` and `x'^2` also work. ASCII letters render in italics unless inside `\mathrm` or `\text`. A typed `-` renders as the Unicode minus sign `−` (U+2212).
- **Fractions and binomials:** `\frac{a}{b}`, `\dfrac{a}{b}`, `\tfrac{a}{b}`, and `\cfrac{a}{b}` all produce the same fraction layout. `\binom{n}{k}`, `\dbinom{n}{k}`, and `\tbinom{n}{k}` put the two parts in parentheses, with no bar between them.
- **Roots:** `\sqrt{x}` and `\sqrt[3]{x}`. The sign grows with what is under it, and the index sits on its hook.
- **Superscripts and subscripts:** `x^2`, `a_i`, `x_i^2`, `r^{n-1}`. For a prescript before a symbol, attach it to an empty group: `{}^{14}\mathrm{C}`.

### Greek letters

As in LaTeX, lowercase letters slant like other variables and uppercase ones stand upright.
Inside `\mathrm` and `\text`, all of them stand upright.
You can also type the letters themselves, such as `μ` for `\mu`.
No serif font in Roblox has slanted Greek letters, so the lowercase ones have no serifs.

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
  - `\text{if } x > 0` preserves spaces between words (collapsing whitespace runs to single spaces) and renders upright plain text. It holds words only, so close it before any math: `\text{if $x > 0$}` draws the dollar signs as typed and lists each in `view.errors`. It needs its braces: `\text a` records `Expected '{...}' after \text at position 1`.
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

### Matrices and cases

- **Matrices:** `\begin{pmatrix} a & b \\ c & d \end{pmatrix}`. `&` starts the next cell and `\\` the next row. `matrix` has no brackets, `pmatrix` has `( )`, `bmatrix` `[ ]`, `Bmatrix` `{ }`, `vmatrix` `| |` and `Vmatrix` `‖ ‖`.
- **Cases:** `\begin{cases} x & \text{if } x \ge 0 \\ -x & \text{otherwise} \end{cases}` has one brace, and its columns start at the left.
- A length after `\\`, as in `\\[4pt]`, is read and has no effect.

## TeX spacing and syntax rules

RhoTeX classifies atoms into TeX's eight spacing classes (`ord`, `op`, `bin`, `rel`, `open`, `close`, `punct`, `inner`) and inserts contextual gaps:

- Binary operators get surrounding space when sitting between operands (`a - b`), and collapse to ordinary symbols when leading (`-b`), trailing, after another operator, a relation, an opening or punctuation, or before a relation, a closing or punctuation.
- Inside superscripts and subscripts, wide and thin gaps collapse to zero except mandatory operator gaps (`ord`/`close`/`inner` next to `op`), keeping exponents tight.

Standard LaTeX parsing rules that often surprise newcomers:

| Intent | Pitfall | Write instead | Why |
| --- | --- | --- | --- |
| Multi-digit exponent | `x^10` | `x^{10}` | Unbraced arguments take one token (`x^10` parses as `x^{1}0`; `\frac12` parses as `\frac{1}{2}`). |
| Thousands separator | `1,000` | `1{,}000` | `,` is punctuation and adds a small trailing gap unless wrapped in braces. |
| Prescript before a symbol | `^{14}\mathrm{C}` | `{}^{14}\mathrm{C}` | A bare leading `^` still draws, but appends `Unexpected token '^'` to `view.errors`. |
| Tilde vs space | `a ~ b` | `a \sim b` | Typed spaces are ignored in math mode and `~` emits a space; use `\sim` for a tilde relation. |

## Formula showcase

These are the exact LaTeX strings behind the six formulas in `docs/example.png` (runnable in [`examples/FormulaGallery.luau`](../examples/FormulaGallery.luau)):

| Formula | LaTeX source |
| --- | --- |
| Quadratic formula | `x = \frac{-b \pm \sqrt{b^2 - 4ac}}{2a}` |
| Definition of the derivative | `f'(x) = \lim_{h \to 0}\frac{f(x + h) - f(x)}{h}` |
| Basel problem | `\sum_{n=1}^{\infty} \frac{1}{n^2} = \frac{\pi^2}{6}` |
| Gaussian integral | `\int_{-\infty}^{\infty} e^{-x^2} \, dx = \sqrt{\pi}` |
| Rotation matrix | `R = \begin{pmatrix} \cos\theta & -\sin\theta \\ \sin\theta & \cos\theta \end{pmatrix}` |
| Absolute value | `\|x\| = \begin{cases} x & \text{if } x \ge 0 \\ -x & \text{otherwise} \end{cases}` |

Game-UI examples using upright labels (`\mathrm`), units, and `\text`:

| Use case | LaTeX source |
| --- | --- |
| XP progression curve | `\mathrm{XP}_n = 100 \cdot n^{1.5}` |
| Armor damage reduction | `D_{\mathrm{net}} = D_{\mathrm{raw}} \cdot \frac{100}{100 + A}` |
| Piecewise bonus condition | `B(k) = \frac{k}{k + 10}\quad \text{if } k > 0` |
| Velocity with SI units | `v = \frac{\Delta x}{\Delta t}\;\mathrm{m/s}` |

Formulas on game screens, as [`examples/GameScreens.luau`](../examples/GameScreens.luau) builds them from the game's own numbers:

| Game screen | LaTeX source |
| --- | --- |
| Damage tooltip | `\left\lfloor 80 \times \frac{100}{100 + 40} \right\rfloor = 57` |
| Price of 25 levels | `\sum_{k=0}^{24} 50 \times 1.15^{k} \approx 10{,}640` |
| Pet odds | `1 - \left(1 - \frac{1}{200}\right)^{300} \approx 78\%` |
| Quiz | `\int_0^1 x^2 \, dx = {?}` |
| Rotation | `\begin{pmatrix} 0.87 & -0.50 \\ 0.50 & 0.87 \end{pmatrix}` |
| Daily reward | `\text{coins} = \begin{cases} 2x & \text{if VIP} \\ x & \text{otherwise} \end{cases}` |

## Unsupported commands and environments

- **Unknown commands:** Rendered as a monospace `Fallback` box containing the command and any immediately following `{...}` brace groups as typed (for example `\hat{x}`).
- **Unknown environments:** Skipped through the matching `\end{name}` (handling same-name nesting) and emitted as a `Fallback` box with `reason = "Unsupported environment: <name>"`. Without that `\end`, the rest of the formula is skipped too, and `view.errors` says that the `\end` is missing.
- Unsupported commands and environments add no entries to `view.errors`, except inside `\text` and `\operatorname`. Those draw plain text, so `\text{a \textbf{b}}` shows the command as its source and records `Unsupported command '\textbf' inside \text at position 9`.
- `\limits` and `\nolimits` need an operator that RhoTeX draws in front of them. `\bigoplus\limits_i` shows `\bigoplus` as its source and records `\limits without an operator at position 10`.

## Not supported yet

These are drawn as their source today, and may be drawn properly in a later minor version:

- **Accents, and lines over or under:** `\hat`, `\vec`, `\bar`, `\overline`, `\dot`, `\tilde`, `\underbrace`.
- **Alphabets and weights:** `\mathbf`, `\mathbb`, `\mathcal`, `\mathit`, `\mathsf`, `\textbf`.
- **Color:** `\color`, `\textcolor` (use `options.color` for a whole formula).
- **Stacking:** `\overset`, `\stackrel`, `\substack`.
- **Environments:** `aligned`, `align`, `array`.
- **Boxes and gaps:** `\boxed`, `\cancel`, `\phantom`.
- **Signs:** `\mapsto`, `\longrightarrow`, `\oplus`, `\otimes`, `\star`, `\dagger`, `\not`, `\pmod`.
- **Chemistry:** `\ce`.
- **Line breaking:** a formula is always one line.

A bracket command that RhoTeX doesn't know after `\left`, `\middle`, `\right` or a `\big` command is different: it isn't drawn at all, and `view.errors` gets a line such as `Unsupported delimiter \uparrow at position 5` for `\big\uparrow`.
Anything else there that is no bracket of RhoTeX's, such as a letter or a typed `⟦`, stays in the formula, and the line says `Expected delimiter at position 5`.

## Broken input and `view.errors`

Malformed LaTeX never throws from `RhoTeX.render` or `RhoTeX.layout` while the limits `maxDepth` and `maxTokens` are on.
RhoTeX draws everything it could read and records each issue with its 1-based byte position in `view.errors`:

- `{a` produces `Missing closing '}' for group at position 1`.
- `\frac{a` produces both `Missing closing '}' for group at position 6` and `Expected argument at position 8`.
- `^{14}C` draws the superscript on an empty base and records `Unexpected token '^' at position 1` (use `{}^{14}\mathrm{C}` to avoid the error).
- `$x^2$` draws the dollar signs as well and records `Unexpected token '$'` for both. Leave such delimiters out, and write a price as `\$5`.
- `x = 1 \\ y = 2` draws both parts on one line and records `Unexpected token '\\' at position 7`, because `\\` and `&` only separate something inside a matrix or `cases`.
- `\left - x \right)` has no bracket after `\left`. Nothing is drawn on that side, the minus stays in the formula, and `Expected delimiter at position 7` is recorded.
- `\begin{pmatrix} a & b` draws the matrix and records `Missing \end{pmatrix} for \begin at position 1`. Inside a group, as in `\frac{\begin{matrix} a & b}{c}`, the matrix ends where the group does. An extra `}` in a matrix inside a group ends it there as well, and so does the `}` of a cell like `{a & b}`, because `&` and `\\` end a cell even inside braces. The messages can then call an `\end` missing that comes later. Anywhere else it runs on to the next `\end`, which may belong to a matrix around it, or to the end of the formula, also inside `\left...\right`.
- Exceeding `maxDepth` (default `16`) skips the over-nested group, such as `{...}`, `\left...\right` or a whole matrix, into a `Fallback` box (`reason = "Max recursion depth exceeded"`) and adds `Maximum recursion depth (16) exceeded at position <pos>` to `view.errors`.
- Exceeding `maxTokens` (default `512`) stops tokenizing and adds `Token limit (512) exceeded at position <pos>` to `view.errors`. A group or a matrix that is cut off there is reported as unclosed too.

A command or an environment that isn't supported is not in this list: it is drawn as its source.
A few things that LaTeX accepts are listed all the same, because no `Fallback` box stands in for them: a command inside `\text` or `\operatorname`, a `$` inside them, an unknown bracket after `\left`, `\middle`, `\right` or a `\big` command, and `\limits` or `\nolimits` after an operator that isn't supported (all described above).
So an empty `view.errors` (`#view.errors == 0`) says that RhoTeX could read the whole formula, and not that it drew every command.
The wording of these messages can change between versions: show them to people, and don't match on their text.
