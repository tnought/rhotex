<h1>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/brand/logo-on-dark.svg">
    <img src="assets/brand/logo-on-light.svg" alt="RhoTeX" width="320">
  </picture>
</h1>

LaTeX math, drawn natively in Roblox.

RhoTeX covers a subset of LaTeX and is written in strict Luau.
It uses only ordinary UI objects (`TextLabel` and `Frame`).
It doesn't use `EditableImage`, so it needs no Mesh / Image API access.

![Six formulas drawn by RhoTeX in Roblox Studio](docs/example.png)

Fractions, superscripts, subscripts, Greek letters and common symbols work today.
Roots, big operators, stretchy brackets and matrices come next.

## Install

With Rojo, put the repository in your project, for example as a submodule in `vendor/rhotex`.
Then map its `src` folder inside `"ReplicatedStorage"`:

```json
"ReplicatedStorage": {
  "RhoTeX": { "$path": "vendor/rhotex/src" }
}
```

If your game doesn't use Rojo, build a place file from a copy of the repository:

1. Run `rokit install`, which needs [Rokit](https://github.com/rojo-rbx/rokit).
2. Run `rojo build default.project.json --output rhotex.rbxlx`.
3. Open `rhotex.rbxlx` in Roblox Studio.
4. Copy `RhoTeX` from `ReplicatedStorage` into your game's `ReplicatedStorage`.

## Draw a formula

Put this in a LocalScript:

```luau
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RhoTeX = require(ReplicatedStorage.RhoTeX)

local gui = Instance.new("ScreenGui")
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.ResetOnSpawn = false
gui.Parent = Players.LocalPlayer.PlayerGui

local view = RhoTeX.render(gui, [[F = G\frac{m_1 m_2}{r^2}]], { fontSize = 40, color = Color3.new(1, 1, 1) })
view.root.AnchorPoint = Vector2.new(0.5, 0.5)
view.root.Position = UDim2.fromScale(0.5, 0.5)
```

`[[ ]]` strings keep backslashes as typed.
In a `"..."` string, double each backslash.
Write only the formula, without `$` signs around it.

A ScreenGui made by a script starts with `ZIndexBehavior` set to `Global`.
With `Global`, a container with a raised ZIndex hides the formula inside it.
`Sibling` avoids that.

The container can be a ScreenGui, a SurfaceGui or any Frame.
`render` also runs in server scripts; if `TextService:GetTextBoundsAsync` cannot measure text on a server, layout falls back to estimated glyph widths.
The first call can yield for a moment while a font loads.

`render` returns these:

| Field | What it is |
| --- | --- |
| `view.root` | The GuiObject to move, anchor or scale; it's a transparent `Frame` for most formulas, but can be a `TextLabel` (as for `x` alone) or what your own renderer returned |
| `view.box` | The root layout box, including `width`, `ascent` and `descent` in pixels |
| `view.errors` | The problems found, see [Broken input](#broken-input) |
| `view:unmount()` | Removes the formula, and calling it twice is fine |

The baseline is `ascent` pixels below the top, which helps you line the formula up with text.

Sizes are in pixels and don't follow the screen.
To scale a formula, put a `UIScale` in `view.root`.

## Options

Pass options as the third argument of `render`.
All of them are optional.

| Option | Default | Meaning |
| --- | --- | --- |
| `fontSize` | 24 | Text size in pixels, rounded and clamped to 1–100 (Roblox draws text at 100 at most) |
| `color` | black | Color of the text and the fraction bars |
| `fonts` | Merriweather, and Roboto Mono for `mono` | A table with `normal` (digits, signs and upright text), `italic` (variables), `op` (function names) and `mono` (source of unsupported commands); leave out the ones you don't change |
| `minFontSize` | 8 | Smallest size for scripts and nested fractions, rounded and clamped to 1–100 |
| `fracScale` | 0.85 | Size of a numerator or denominator compared with the text around the fraction |
| `scriptScale` | 0.7 | Size of a superscript or subscript compared with the text around it |
| `ascentRatio` | 0.78 | Where a font's baseline is, as a share of the text size below the top of the line |
| `mathAxisRatio` | 0.25 | Height of a fraction bar above the baseline, as a share of the text size |
| `maxDepth` | 16 | How many nested groups, fractions, scripts, roots, `\left...\right` blocks, matrices or `\mathrm` blocks can sit inside each other; anything deeper shows its source and is reported in `errors` |
| `maxTokens` | 512 | Most tokens read from the source (each letter, number, command, brace, operator or punctuation mark counts as one); the rest is left out and reported in `errors` |
| `measureText` | built in | Your own function for measuring text, of the type `MeasureFn` in `src/MathLayout.luau` |
| `measureFallback` | the one you registered | Size of what your own `Fallback` renderer draws, see [Your own renderers](#your-own-renderers) |

Each entry in `fonts` is a `FontSpec` table with `family: string`, plus optional `weight: Enum.FontWeight`, `style: Enum.FontStyle`, or `fontFace: Font` (when set, `fontFace` overrides the other fields, which lets you pass Creator Store fonts from `Font.fromId`).

Merriweather draws old-style digits, so 3, 4, 5, 7 and 9 hang below the line.
Roblox can't switch them to full-height digits.
Source Sans Pro and Roboto have full-height digits and look right with the default ratios.
This sample uses `RhoTeX` and `gui` from the first one:

```luau
local family = "rbxasset://fonts/families/SourceSansPro.json"

RhoTeX.render(gui, [[c = 299{,}792{,}458]], {
	fonts = {
		normal = { family = family },
		italic = { family = family, style = Enum.FontStyle.Italic },
		op = { family = family },
	},
})
```

## What you can write

- Letters, digits, brackets and primes as you type them: `f'(x) = 2x`.
  Letters come out in italics.
- Fractions: `\frac{a}{b}`.
  `\dfrac` and `\tfrac` give the same result.
- Superscripts and subscripts: `x^2`, `a_i`, `x_i^2`, `r^{n-1}`.
  To put one in front of a letter, start with empty braces: `{}^{14}\mathrm{C}`.
- Greek: `\alpha \beta \gamma \delta \epsilon \varepsilon \zeta \eta \theta \vartheta \iota \kappa \lambda \mu \nu \xi \pi \rho \sigma \tau \upsilon \phi \varphi \chi \psi \omega` and `\Gamma \Delta \Theta \Lambda \Xi \Pi \Sigma \Phi \Psi \Omega`.
- Operators: `+ - * /`, `\pm \mp \times \div \cdot \cup \cap`.
- Relations: `= < >`, `\le \leq \ge \geq \ne \neq \approx \equiv \sim \in \notin \subset \subseteq` (`\sim` draws ASCII `~` because the default font lacks U+223C).
- Arrows: `\to \rightarrow \leftarrow \Rightarrow \Leftarrow \Leftrightarrow`.
- Other symbols: `\infty \partial \nabla \forall \exists \emptyset \dots \ldots \cdots \degree`.
- Functions: `\sin \cos \tan \cot \sec \csc \arcsin \arccos \arctan \sinh \cosh \tanh \log \ln \exp \lim \det \max \min \gcd \mod`, and any other name with `\operatorname{name}`.
- Upright text: `\text{if } x > 0` keeps its spaces.
  `\mathrm{kg}` ignores them and reads the rest as math, as in `\mathrm{m/s^2}`.
- Spaces: `~`, `\,`, `\:`, `\;` and `\ ` (backslash, space) are all one space wide.
  `\quad` is four and `\qquad` eight.
- Characters with a meaning in LaTeX: `\{ \} \% \_ \& \# \$ \|`.

RhoTeX spaces symbols the way TeX does.
`a-b` gets room around the minus, `-b` doesn't, and exponents stay tight.

As in LaTeX:

- `x^10` is x to the power 1, followed by 0.
  Write `x^{10}`.
  In the same way, `\frac12` is one half.
- Typed spaces don't show, and a typed `~` is a space rather than a tilde.
  Use `~` or `\,` for spaces, and `\sim` for a tilde.
- A comma adds a small gap.
  Write `1{,}000` for a number.

The limit of `\lim` sits beside it, as in LaTeX's inline style.

## Not drawn yet

These are read but show a placeholder:

| What you write | What you see |
| --- | --- |
| `\sqrt` | `[Sqrt]` |
| `\left` with `\right` | `[Delim]` |
| `\sum \prod \int \iint \iiint \oint \bigcup \bigcap` | `[BigOp]` |
| The environments `matrix pmatrix bmatrix Bmatrix vmatrix Vmatrix` | `[Matrix]` |

Any other command or environment shows its own source, so `\binom{n}{k}` appears as you typed it.
Placeholders and unsupported commands don't count as errors.
For now, use plain `( )` and `[ ]`, which keep the height of the text.

## Broken input

Broken TeX doesn't throw.
RhoTeX draws what it could read and lists the problems in `view.errors`, each with its position.
For example, `{a` gives `Missing closing '}' for group at position 1`, and `\frac{a` reports both `Missing closing '}' for group at position 6` and `Expected argument at position 8`.
The list is empty when all is well.

## Your own renderers

`RhoTeX.registerRenderer(kind, handler, measure)` replaces the active handler for one kind of box in every later `render` call.
The kinds are `Text`, `Rule` (fraction bars), `Group` and `Fallback` (whatever RhoTeX can't draw).

- Only one handler per kind is active at a time; registering a new one replaces the previous one.
- The handler receives `(box, context)` where `context` has `color` and `renderBox(child)`, and returns a `GuiObject`.
  RhoTeX sets its `Position` and `Size` from the box (`x`, `y`, `width`, `ascent + descent`).
- Only `Fallback` accepts a `measure` function; passing `measure` for any other kind throws an error.
  Registering a new `Fallback` handler without `measure` clears any previously registered `measure`.
- For `Fallback`, `box.payload.rawTex` is the source, including constructs that show a placeholder such as `\sqrt{x}`.
  `measure(rawTex, fontSize)` returns a table with the fields `width`, `ascent` and `descent` in pixels, so the formula leaves room for your drawing.
- Both functions can return `nil` for input they don't handle, and RhoTeX then draws it with the built-in renderer.
- Pass `nil` as the handler to restore the built-in renderer (and clear `measure` for `Fallback`).

Each `box` has `kind`, `x`, `y`, `width`, `ascent`, `descent`, `payload` and optional `children`:

| Kind | `box.payload` fields |
| --- | --- |
| `Text` | `text`, `style`, `font` (`FontSpec`), `fontSize` |
| `Rule` | `thickness` |
| `Group` | `ruleY` on fractions; empty table otherwise |
| `Fallback` | `text`, `rawTex`, `reason`, `font` (`FontSpec`), `fontSize` |

To convert `box.payload.font` to a Roblox `Font` inside a custom handler, call `MathLayout.resolveFontFace(box.payload.font)` from `ReplicatedStorage.RhoTeX.MathLayout`.

This sample draws `\coin` as a picture (`gui` is the ScreenGui from the first sample):

```luau
RhoTeX.registerRenderer("Fallback", function(box)
	if box.payload.rawTex ~= "\\coin" then
		return nil
	end
	local image = Instance.new("ImageLabel")
	image.BackgroundTransparency = 1
	image.Image = "rbxassetid://YOUR_IMAGE_ID"
	return image
end, function(rawTex, fontSize)
	if rawTex ~= "\\coin" then
		return nil
	end
	return { width = fontSize, ascent = math.round(fontSize * 0.8), descent = math.round(fontSize * 0.2) }
end)

RhoTeX.render(gui, [[5\coin + 3\coin = 8\coin]])
```

A renderer built on `EditableImage` could plug in here.
RhoTeX doesn't contain one.

## Text from players

Formulas you write yourself need no filtering.
Text you don't control does: what players type, what a web server sends, and what you saved earlier.

- For that text, Roblox requires `TextService:FilterStringAsync()` on the server before anyone else sees it.
  Then call `GetNonChatStringForBroadcastAsync()` for text everyone sees, or `GetNonChatStringForUserAsync()` for one user.
- Filter once per submission, not at each keystroke.
  Filter saved formulas again when you load them.
- If the filter call fails, show the formula to nobody.
  It always fails when the author isn't in the current server, so saved formulas can only be refiltered with the author's `UserId` when that author joins.
- Accept at most one submission per player every 60 seconds.
  Enforce it on the server, because players can bypass a timer that runs on the client.
- Filtering the source isn't enough, because markup can split a word: `b{}a{}d` is drawn as "bad".
  Filter the text that will be drawn as well.
  If you register a custom `Fallback` renderer (for example for `\sqrt` or matrices), `drawnText(view.box)` sees only the placeholder (such as `[Sqrt]`) or the raw source, so filter the inner text it renders too.

Roblox removes games that show unfiltered text.
It also limits a game's text features for at least 24 hours when players hold conversations outside `TextChatService`.
It lifts the limit only after you publish an update, and repeated violations can still get the game taken down.
A formula board must not become a chat.

This server Script handles formulas that players submit.
It expects two RemoteEvents in ReplicatedStorage, `SubmitFormula` and `ShowFormula`.
On the client, call `RhoTeX.render` when `ShowFormula` fires.
The script ignores empty input, formulas over 200 bytes, formulas changed in any way by the filter, and submissions sent within 60 seconds of the player's last one.

```luau
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")

local RhoTeX = require(ReplicatedStorage.RhoTeX)

local COOLDOWN_SECONDS = 60
local MAX_LENGTH = 200

local submitFormula = ReplicatedStorage:WaitForChild("SubmitFormula") :: RemoteEvent
local showFormula = ReplicatedStorage:WaitForChild("ShowFormula") :: RemoteEvent
local lastSubmit: { [Player]: number } = {}

-- Avoids server-side font measurement when extracting text for filtering.
local function zeroMeasure()
	return { width = 0, height = 0 }
end

-- What players will read. The source can hide it: b{}a{}d is drawn as "bad".
local function drawnText(box: RhoTeX.Box): string
	local text = box.payload.text or ""
	for _, child in ipairs(box.children or {}) do
		text ..= drawnText(child)
	end
	return text
end

-- Filters the source and the drawn text in one call, so each submission counts once.
local function passesFilter(tex: string, userId: number): boolean
	local folder = Instance.new("Folder")
	local ok, unchanged = pcall(function()
		local view = RhoTeX.render(folder, tex, { measureText = zeroMeasure })
		local text = `{tex} {drawnText(view.box)}`
		view:unmount()
		return TextService:FilterStringAsync(text, userId):GetNonChatStringForBroadcastAsync() == text
	end)
	folder:Destroy()
	return ok and unchanged
end

submitFormula.OnServerEvent:Connect(function(player: Player, tex: unknown)
	if type(tex) ~= "string" or #tex == 0 or #tex > MAX_LENGTH or not string.find(tex, "%S") then
		return
	end

	local now = os.clock()
	local last = lastSubmit[player]
	if last and now - last < COOLDOWN_SECONDS then
		return
	end
	lastSubmit[player] = now

	if passesFilter(tex, player.UserId) then
		showFormula:FireAllClients(tex)
	end
end)

Players.PlayerRemoving:Connect(function(player)
	lastSubmit[player] = nil
end)
```

Read more in Roblox's docs:

- [Text filtering](https://create.roblox.com/docs/ui/text-filtering)
- [Temporary text limits](https://create.roblox.com/docs/ui/temporary-limits)
- [Chat system guidelines](https://create.roblox.com/docs/chat/guidelines)

## How it works

The code in `src` has three layers:

- `MathParser` turns TeX into a syntax tree, and is plain Luau without Roblox objects.
- `MathLayout` turns the tree into boxes with positions and sizes.
- `MathRenderer` turns boxes into GuiObjects.

## Development

Run `rokit install`, then `lune run scripts/test`.
To run one spec, add part of its file name: `lune run scripts/test MathLayout`.

The tests run without Studio.
CI also checks formatting with StyLua, lint with selene, and strict types with luau-lsp under both of Luau's type solvers.

To run the specs inside Studio, build `test.project.json`, which keeps `src` and `tests` side by side as the specs expect.
Then `require` a spec from a script: it runs at once and returns how many checks passed and failed.

## License

MIT, see `LICENSE`.

RhoTeX is an independent project.
It isn't affiliated with or endorsed by Roblox Corporation or the LaTeX Project.

The rho in the logo comes from a KaTeX font and the name is drawn from STIX Two Text, both under the SIL Open Font License 1.1.
