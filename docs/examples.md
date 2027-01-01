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
| [`examples/FormulaGallery.luau`](../examples/FormulaGallery.luau) | All six formulas from `docs/example.png` plus six Roblox game-UI equations in light and dark card grids |
| [`examples/ReactiveFormulaCard.luau`](../examples/ReactiveFormulaCard.luau) | Replacing formulas with `view:unmount()`, fitting wide formulas with `UIScale`, and displaying `view.errors` |
| [`examples/InlineBaseline.luau`](../examples/InlineBaseline.luau) | Aligning a formula inline with a `TextLabel` via `view.box.ascent` and an optional baseline guide line |
| [`examples/TypographyAndRules.luau`](../examples/TypographyAndRules.luau) | The default fonts compared with Merriweather's old-style digits (`fonts.digit`) and with Source Sans Pro, `Font.fromId`, custom scales, and a rounded `"Rule"` handler |
| [`examples/CustomFallbackRenderer.luau`](../examples/CustomFallbackRenderer.luau) | Custom `\coin` badge, styling Phase 2 `\sqrt` placeholders via `box.payload.rawTex`, `measure`, and per-call `options.measureFallback` |
| [`examples/WorldChalkboard.luau`](../examples/WorldChalkboard.luau) | Mounting formulas on a `Part` `SurfaceGui` chalkboard and a `BillboardGui` with a scoped `UIStroke` `"Text"` renderer |
| [`examples/PlayerFormulaBoardServer.luau`](../examples/PlayerFormulaBoardServer.luau) | Server-side `TextService:FilterStringAsync()` (raw TeX + drawn text) and 60-second per-player rate limiting |
| [`examples/PlayerFormulaBoardClient.luau`](../examples/PlayerFormulaBoardClient.luau) | Client companion: local preview with `view.errors`, 60-second cooldown UI, and `ShowFormula` board updates |
| [`examples/HeadlessValidation.luau`](../examples/HeadlessValidation.luau) | Pure `MathParser.parse` AST validation (rejecting errors, fallbacks, or Phase 2 nodes) and offline `MathLayout.layout` sizing |
| [`examples/StudioShowcase.luau`](../examples/StudioShowcase.luau) | Tabbed Studio runner mounting all eight views plus the 3D world demos |

## Recipe 1: Updating formulas cleanly (`view:unmount()` and `view.errors`)

When a formula changes dynamically (a quiz question, live stat tooltip, or player preview), unmount the previous `View` before rendering the next one, fit wide boxes with `UIScale`, and inspect `view.errors`:

```luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RhoTeX = require(ReplicatedStorage.RhoTeX)

local function createFormulaSlot(stage: Frame, errorLabel: TextLabel, maxWidth: number)
	local currentView: RhoTeX.View? = nil

	local function setFormula(tex: string): RhoTeX.View
		if currentView then
			currentView:unmount()
			currentView = nil
		end

		local view = RhoTeX.render(stage, tex, {
			fontSize = 34,
			color = Color3.new(1, 1, 1),
		})
		view.root.AnchorPoint = Vector2.new(0.5, 0.5)
		view.root.Position = UDim2.fromScale(0.5, 0.5)

		if view.box.width > maxWidth and view.box.width > 0 then
			local scale = Instance.new("UIScale")
			scale.Scale = maxWidth / view.box.width
			scale.Parent = view.root
		end

		errorLabel.Text = if #view.errors == 0 then "" else table.concat(view.errors, " | ")
		currentView = view
		return view
	end

	return setFormula
end
```

Full interactive version: [`examples/ReactiveFormulaCard.luau`](../examples/ReactiveFormulaCard.luau).

## Recipe 2: 3D chalkboard (`SurfaceGui`) and outlined overhead tag (`BillboardGui`)

`RhoTeX.render` accepts any `Instance` container, including a `SurfaceGui` on a world `Part` or a `BillboardGui` above a character or NPC.
For bright 3D scenes, register a scoped `"Text"` renderer that attaches a `UIStroke`, then restore the built-in handler with `pcall` cleanup:

```luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RhoTeX = require(ReplicatedStorage.RhoTeX)
local MathLayout = require(ReplicatedStorage.RhoTeX.MathLayout)

local function mountOutlinedBillboard(adornee: BasePart, tex: string): RhoTeX.View
	local billboard = Instance.new("BillboardGui")
	billboard.Adornee = adornee
	billboard.Size = UDim2.fromOffset(300, 96)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, 3.2, 0)
	billboard.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	billboard.Parent = adornee

	RhoTeX.registerRenderer("Text", function(box, context)
		local label = Instance.new("TextLabel")
		label.Text = box.payload.text
		label.FontFace = MathLayout.resolveFontFace(box.payload.font)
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
	end)

	local ok, viewOrErr = pcall(function()
		return RhoTeX.render(billboard, tex, {
			fontSize = 34,
			color = Color3.fromRGB(255, 244, 186),
		})
	end)
	RhoTeX.registerRenderer("Text", nil)
	if not ok then
		error(viewOrErr, 0)
	end

	viewOrErr.root.AnchorPoint = Vector2.new(0.5, 0.5)
	viewOrErr.root.Position = UDim2.fromScale(0.5, 0.5)
	return viewOrErr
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

See [`examples/TypographyAndRules.luau`](../examples/TypographyAndRules.luau) for a side-by-side comparison of the default fonts, `fonts.digit` with Merriweather's old-style digits, and Source Sans Pro, a `Font.fromId` helper for Creator Store fonts, compact `fracScale`/`scriptScale` settings, and a scoped `"Rule"` renderer adding `UICorner` and an accent color to fraction bars.
See also [Configuration](configuration.md) and [Custom renderers](custom-renderers.md).

## Recipe 5: Custom `Fallback` badges and Phase 2 `rawTex` handling

See [`examples/CustomFallbackRenderer.luau`](../examples/CustomFallbackRenderer.luau) for rendering a custom `\coin` token, styling Phase 2 `\sqrt{...}` placeholders using `box.payload.rawTex`, supplying a `measure` callback, and overriding dimensions for one render call with `options.measureFallback`.

## Recipe 6: Complete player formula board (client + server)

See [Player input safety](player-input-safety.md) for the full compliance checklist and inline code, or inspect the runnable pair directly:

- Server filtering and 60-second cooldown: [`examples/PlayerFormulaBoardServer.luau`](../examples/PlayerFormulaBoardServer.luau)
- Client local preview, cooldown countdown, and shared board mount: [`examples/PlayerFormulaBoardClient.luau`](../examples/PlayerFormulaBoardClient.luau)

## Recipe 7: Headless AST validation and offline sizing

Use `MathParser.parse` and `MathLayout.layout` directly when you want to validate expressions or estimate layout dimensions without creating Roblox UI instances:

```luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MathParser = require(ReplicatedStorage.RhoTeX.MathParser)

local function hasOnlyPhase1Nodes(node: MathParser.AstNode): boolean
	if node.kind == "Row" then
		for _, child in ipairs(node.children) do
			if not hasOnlyPhase1Nodes(child) then
				return false
			end
		end
		return true
	elseif node.kind == "Frac" then
		return hasOnlyPhase1Nodes(node.num) and hasOnlyPhase1Nodes(node.den)
	elseif node.kind == "Script" then
		local okSup = if node.sup then hasOnlyPhase1Nodes(node.sup) else true
		local okSub = if node.sub then hasOnlyPhase1Nodes(node.sub) else true
		return hasOnlyPhase1Nodes(node.base) and okSup and okSub
	elseif node.kind == "Glyph" then
		return true
	end
	return false
end

local function isPhase1Valid(tex: string): boolean
	local parsed = MathParser.parse(tex)
	return #parsed.errors == 0 and hasOnlyPhase1Nodes(parsed.ast)
end
```

Full validator and offline box-size estimator: [`examples/HeadlessValidation.luau`](../examples/HeadlessValidation.luau).
