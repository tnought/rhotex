# Examples

Runnable `--!strict` Luau examples live in [`examples/`](../examples/) and are checked by CI (formatting, linting, strict types under both Luau solvers, and Rojo build).

## Run the interactive Studio showcase

Build a playable Roblox Studio place containing every 2D example in a tabbed window plus the 3D `SurfaceGui` chalkboard and `BillboardGui` overhead label in `Workspace`:

```sh
rokit install
rojo build examples.project.json --output rhotex-examples.rbxlx
```

Open `rhotex-examples.rbxlx` in Roblox Studio and click **Play**.
Use **Hide 2D Showcase** in the top-right corner to inspect the 3D chalkboard and overhead tag in front of the spawn point.
To live-sync edits instead of rebuilding, run `rojo serve examples.project.json` and connect from the Rojo Studio plugin.

## Example catalog

| Script | What it demonstrates |
| --- | --- |
| [`examples/FormulaGallery.luau`](../examples/FormulaGallery.luau) | The six formulas of `docs/example.png` and six equations for game UI, in light and dark card grids |
| [`examples/GameScreens.luau`](../examples/GameScreens.luau) | Six game screens with a formula in them, built from the numbers the game itself uses: a damage tooltip, the price of many levels, pet odds, a quiz, a rotation matrix and a daily reward |
| [`examples/FitFormula.luau`](../examples/FitFormula.luau) | A helper that centers a formula in its frame and shrinks it while the frame is too small, as on a phone; the gallery and `FormulaSlot` use it |
| [`examples/FormulaSlot.luau`](../examples/FormulaSlot.luau) | A helper for a formula that changes: only the newest one stays, also when two changes come while a font is loading; the game screens, the reactive card and the player board use it |
| [`examples/ReactiveFormulaCard.luau`](../examples/ReactiveFormulaCard.luau) | Replacing a formula while the player types, fitting wide and tall ones into the card, and displaying `view.errors` and the commands that aren't supported |
| [`examples/InlineBaseline.luau`](../examples/InlineBaseline.luau) | Aligning a formula inline with a `TextLabel` via `view.box.ascent` and an optional baseline guide line |
| [`examples/TypographyAndRules.luau`](../examples/TypographyAndRules.luau) | The default fonts compared with Merriweather's old-style digits (`fonts.digit`) and with Source Sans Pro, `Font.fromId`, custom scales, and a rounded `"Rule"` handler for one formula |
| [`examples/CustomFallbackRenderer.luau`](../examples/CustomFallbackRenderer.luau) | Commands of your own: a `\coin` badge, and `\key{E}` as a keycap with its argument read from `box.payload.rawTex`, for some formulas (`options.renderers` and `options.measureFallback`) or for the whole game |
| [`examples/WorldChalkboard.luau`](../examples/WorldChalkboard.luau) | Mounting the quadratic formula and the derivative on a `Part` `SurfaceGui` chalkboard, and a `BillboardGui` whose own `"Text"` handler outlines the text with `UIStroke` |
| [`examples/PlayerFormulaBoardServer.luau`](../examples/PlayerFormulaBoardServer.luau) | Server-side `TextService:FilterStringAsync()` (raw TeX + drawn text) and 60-second per-player rate limiting |
| [`examples/PlayerFormulaBoardClient.luau`](../examples/PlayerFormulaBoardClient.luau) | Client companion: local preview with `view.errors` and a note when a command isn't supported, a countdown in the button during the cooldown, and `ShowFormula` board updates, with large formulas shrunk to fit |
| [`examples/HeadlessValidation.luau`](../examples/HeadlessValidation.luau) | Checking a formula before anyone sees it, without creating UI: `RhoTeX.layout` for errors and fallbacks, and with a fixed-width measurer for the size |
| [`examples/StudioShowcase.luau`](../examples/StudioShowcase.luau) | Tabbed Studio runner with all nine views, in a list that scrolls on phones, plus the 3D world demos |

### Copying an example into your game

Most examples require RhoTeX with `require("../src")`, which works inside this repository, and some require a helper beside them, such as `./FormulaSlot` or `./FitFormula`.
Copy those helpers too, and point the `../src` lines to where RhoTeX is in your game, such as `ReplicatedStorage.Packages.RhoTeX`.

## Recipe 1: Formulas that change (`FormulaSlot` and `view.errors`)

A formula that changes, such as a quiz question, a live stat tooltip or a player's preview, has to take the place of the one before it.
`RhoTeX.render` can wait for a font, so a second change can come before the first is drawn, and without care both formulas stay on screen.
The helper in [`examples/FormulaSlot.luau`](../examples/FormulaSlot.luau) keeps only the newest one:

```luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local formulaSlot = require(ReplicatedStorage.FormulaSlot)

local function previewInput(input: TextBox, stage: Frame, errorLabel: TextLabel)
	local slot = formulaSlot(stage, { fontSize = 34, color = Color3.new(1, 1, 1) })

	local function update()
		local view = slot.show(input.Text)
		if view then
			errorLabel.Text = table.concat(view.errors, " | ")
		end
	end
	input:GetPropertyChangedSignal("Text"):Connect(update)
	update()
end
```

`slot.show` returns the new `View`, or nil if a newer formula has taken its place before it was drawn.
`slot.clear()` takes the formula away.
[Getting started](getting-started.md#return-value-view-and-updating-formulas) shows the same without a helper.

`FormulaSlot` fits each formula into its frame with the helper in [`examples/FitFormula.luau`](../examples/FitFormula.luau).
Copy both into your game and point their `require` lines to RhoTeX.
`FitFormula` centers the formula, and shrinks it while its frame is too small, also when the frame changes its size later, as when a phone is turned.
Give the frame a size of its own: one with `AutomaticSize` would follow the formula instead.

Full interactive version: [`examples/ReactiveFormulaCard.luau`](../examples/ReactiveFormulaCard.luau).

## Recipe 2: 3D chalkboard (`SurfaceGui`) and outlined overhead tag (`BillboardGui`)

`RhoTeX.render` accepts any `Instance` container, including a `SurfaceGui` on a world `Part` or a `BillboardGui` above a character or NPC.
For bright 3D scenes, pass a `"Text"` handler in `options.renderers` that adds a `UIStroke`.
It's for this one formula, and all others keep their look:

```luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RhoTeX = require(ReplicatedStorage.RhoTeX)

local function drawOutlinedText(box: RhoTeX.Box, context: RhoTeX.RenderContext): GuiObject
	local label = Instance.new("TextLabel")
	label.Text = box.payload.text
	label.FontFace = RhoTeX.resolveFontFace(box.payload.font)
	label.TextSize = box.payload.fontSize
	label.TextColor3 = context.color
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Top
	label.RichText = false
	label.AutoLocalize = false

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(16, 18, 24)
	stroke.Thickness = 2
	stroke.Parent = label
	return label
end

local function mountOutlinedBillboard(adornee: BasePart, tex: string): RhoTeX.View
	local billboard = Instance.new("BillboardGui")
	billboard.Adornee = adornee
	billboard.Size = UDim2.fromOffset(300, 96)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, 3.2, 0)
	billboard.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	billboard.Parent = adornee

	local view = RhoTeX.render(billboard, tex, {
		fontSize = 34,
		color = Color3.fromRGB(255, 244, 186),
		renderers = { Text = drawOutlinedText },
	})
	view.root.AnchorPoint = Vector2.new(0.5, 0.5)
	view.root.Position = UDim2.fromScale(0.5, 0.5)
	return view
end
```

Full chalkboard + overhead tag demo: [`examples/WorldChalkboard.luau`](../examples/WorldChalkboard.luau).

## Recipe 3: Inline baseline alignment with a `TextLabel`

To place a formula inline beside normal UI text so tall fractions and scripts stay on the same baseline, compute a shared `baselineY = math.max(labelAscent, view.box.ascent)` and offset the label and `view.root` from it:

```luau
local TextService = game:GetService("TextService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RhoTeX = require(ReplicatedStorage.RhoTeX)

local function mountInlineFormula(container: Instance, prefix: string, tex: string, fontSize: number): Frame
	local font = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Light)
	local params = Instance.new("GetTextBoundsParams")
	params.Text = prefix
	params.Font = font
	params.Size = fontSize
	params.Width = 0
	local bounds = TextService:GetTextBoundsAsync(params)
	local labelAscent = math.round(bounds.Y * 0.78)

	local row = Instance.new("Frame")
	row.BackgroundTransparency = 1
	row.Parent = container

	local view = RhoTeX.render(row, tex, { fontSize = fontSize, color = Color3.new(1, 1, 1) })
	local baselineY = math.max(labelAscent, view.box.ascent)

	local label = Instance.new("TextLabel")
	label.Text = prefix
	label.FontFace = font
	label.TextSize = fontSize
	label.TextColor3 = Color3.new(1, 1, 1)
	label.BackgroundTransparency = 1
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Top
	label.Position = UDim2.fromOffset(0, baselineY - labelAscent)
	label.Size = UDim2.fromOffset(math.ceil(bounds.X), math.ceil(bounds.Y))
	label.AutoLocalize = false
	label.Parent = row

	view.root.Position = UDim2.fromOffset(math.ceil(bounds.X) + 6, baselineY - view.box.ascent)
	row.Size = UDim2.fromOffset(
		math.ceil(bounds.X) + 6 + view.box.width,
		baselineY + math.max(bounds.Y - labelAscent, view.box.descent)
	)
	return row
end
```

Full version with toggleable baseline guide: [`examples/InlineBaseline.luau`](../examples/InlineBaseline.luau).

## Recipe 4: Fonts for digits, Creator Store fonts, and styled fraction bars

See [`examples/TypographyAndRules.luau`](../examples/TypographyAndRules.luau) for a side-by-side comparison of the default fonts, `fonts.digit` with Merriweather's old-style digits, and Source Sans Pro, a `Font.fromId` helper for Creator Store fonts, compact `fracScale`/`scriptScale` settings, and a `"Rule"` handler for one formula that gives its fraction bars round ends and a color of their own.
See also [Configuration](configuration.md) and [Custom renderers](custom-renderers.md).

## Recipe 5: Commands of your own

A command that RhoTeX doesn't know reaches the `"Fallback"` handler with its source in `box.payload.rawTex`, including any `{...}` right after it.
So a command you make up can have an argument, like `\key{E}` for a keycap.
Run this once when your game starts, and every formula drawn after that can use it:

```luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RhoTeX = require(ReplicatedStorage.RhoTeX)

local KEY_PATTERN = "^\\key{(.*)}$"

RhoTeX.registerRenderer("Fallback", function(box, context)
	local key = string.match(box.payload.rawTex, KEY_PATTERN)
	if not key then
		return nil -- everything else keeps its usual look
	end
	local cap = Instance.new("TextLabel")
	cap.BackgroundColor3 = Color3.fromRGB(64, 74, 100)
	cap.FontFace = Font.fromEnum(Enum.Font.SourceSansBold)
	cap.Text = key
	cap.TextColor3 = context.color
	cap.TextSize = math.round(box.payload.fontSize * 0.72)
	cap.AutoLocalize = false
	return cap
end, function(rawTex, fontSize)
	local key = string.match(rawTex, KEY_PATTERN)
	if not key then
		return nil
	end
	return {
		width = math.round((0.55 + 0.45 * #key) * fontSize),
		ascent = math.round(fontSize * 0.8),
		descent = math.round(fontSize * 0.2),
	}
end)
```

[`examples/CustomFallbackRenderer.luau`](../examples/CustomFallbackRenderer.luau) also draws `\coin` as a badge.
It passes the handler in `options.renderers` instead, so that only its own formulas have these commands, and draws a wider coin in one of them with another `options.measureFallback`.

## Recipe 6: Complete player formula board (client + server)

See [Player input safety](player-input-safety.md) for the full compliance checklist and inline code, or inspect the runnable pair directly:

- Server filtering and 60-second cooldown: [`examples/PlayerFormulaBoardServer.luau`](../examples/PlayerFormulaBoardServer.luau)
- Client local preview, cooldown countdown, and shared board mount: [`examples/PlayerFormulaBoardClient.luau`](../examples/PlayerFormulaBoardClient.luau)

## Recipe 7: Checking and measuring a formula without drawing it

`RhoTeX.layout` gives a formula's boxes and errors without creating any UI instances.
Use it to check what a player typed, or to estimate a size:

```luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RhoTeX = require(ReplicatedStorage.RhoTeX)

local function hasFallback(box: RhoTeX.Box): boolean
	if box.kind == "Fallback" then
		return true
	end
	for _, child in ipairs(box.children or {}) do
		if hasFallback(child) then
			return true
		end
	end
	return false
end

-- True if the whole formula can be drawn: no errors, and nothing that would show as raw code.
local function canDraw(tex: string): boolean
	local result = RhoTeX.layout(tex, {
		measureText = function(text, _font, fontSize)
			local count = utf8.len(text) or #text
			return { width = math.ceil(count * fontSize * 0.55), height = fontSize }
		end,
		-- Without this, a measurer that your game registered would run here.
		measureFallback = function()
			return nil
		end,
	})
	return #result.errors == 0 and not hasFallback(result.box)
end
```

These two functions never wait for a font, so `canDraw` answers at once.
Leave both out to get the sizes that `RhoTeX.render` would use on a screen.
A command that your game draws with a `Fallback` handler of its own is still a `Fallback` box: if you have such commands, let `hasFallback` skip them.

Full validator and offline box-size estimator: [`examples/HeadlessValidation.luau`](../examples/HeadlessValidation.luau).
