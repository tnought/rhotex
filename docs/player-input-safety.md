# Player input safety

Formulas authored directly by the developer need no text filtering.
Any formula whose text you do not control—including player input, external HTTP responses, or previously saved player formulas—must be filtered and rate-limited on the server before any other player sees it.

## Roblox policy requirements

- **Filter on the server:** Call `TextService:FilterStringAsync(text, authorUserId)` on the server, then call `GetNonChatStringForBroadcastAsync()` when broadcasting to all players or `GetNonChatStringForUserAsync(recipientUserId)` when showing text to one player ([Roblox Text Filtering docs](https://create.roblox.com/docs/ui/text-filtering)).
- **Filter per submission and on reload:** Filter once when a formula is submitted (not on every keystroke), and refilter saved formulas when loading them.
- **Fail closed:** If `FilterStringAsync` or its result call fails, show the formula to nobody. Filtering always fails when the author is not in the current server, so saved formulas can only be refiltered under the author's `UserId` while that author is connected.
- **Rate-limit on the server:** Enforce at most one submission per player every 60 seconds on the server so clients cannot bypass the cooldown ([Roblox Temporary Text Limits docs](https://create.roblox.com/docs/ui/temporary-limits)).
- **Do not build chat outside `TextChatService`:** Roblox removes experiences that display unfiltered text and applies temporary text limits (at least 24 hours, lifted only after publishing a fix, with takedown risk on repeat violations) when players hold free-form conversations outside `TextChatService` ([Roblox Chat System Guidelines](https://create.roblox.com/docs/chat/guidelines)).

## Math-specific filtering caveats

- **Markup can split blocked words:** Filtering only the raw LaTeX string misses split words such as `b{}a{}d`, which renders visually as `bad`. Filter both the raw TeX source and the extracted drawn text together in a single `FilterStringAsync` call.
- **Custom `Fallback` renderers:** Walking the boxes of a formula extracts `box.payload.text`, which holds the raw source for unsupported commands. Shapes carry the character they stand for there too, such as `√` for a root sign, so the walk still finds everything a player reads. If you attach a custom `Fallback` renderer that displays inner text or labels, extract and filter that inner text as well.
- **Known script-order limit:** Walking boxes in tree order still misses words split vertically across scripts (for example `b_a^d`) and words read down a column of a matrix. If your game exposes a public formula board, pair filtering with tighter command or length constraints as needed.

## Reference server script

This `Script` expects two `RemoteEvent` instances in `ReplicatedStorage`: `SubmitFormula` and `ShowFormula`.
On the client, call `RhoTeX.render` when `ShowFormula` fires.
The script rejects non-strings, empty or whitespace-only strings, formulas longer than 200 bytes, submissions within 60 seconds of a player's previous submission, and any formula altered by Roblox's text filter:

```luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")

local RhoTeX = require(ReplicatedStorage.RhoTeX)

local COOLDOWN_SECONDS = 60
local MAX_LENGTH = 200

local submitFormula = ReplicatedStorage:WaitForChild("SubmitFormula") :: RemoteEvent
local showFormula = ReplicatedStorage:WaitForChild("ShowFormula") :: RemoteEvent

-- By UserId, and kept when a player leaves: whoever joins again still has to wait.
local lastSubmit: { [number]: number } = {}

-- The server only reads the text of a formula, so it doesn't measure any.
local function zeroMeasure()
	return { width = 0, height = 0 }
end

-- What players will read. The source can hide it: b{}a{}d is drawn as "bad". A box with a text stands for that text, and
-- the boxes in it are only the parts that it's drawn with.
local function drawnText(box: RhoTeX.Box): string
	if box.payload.text then
		return box.payload.text
	end
	local text = ""
	for _, child in ipairs(box.children or {}) do
		text ..= drawnText(child)
	end
	return text
end

-- Filters the source and the drawn text in one call, so each submission counts once.
local function passesFilter(tex: string, userId: number): boolean
	local ok, unchanged = pcall(function()
		local text = `{tex} {drawnText(RhoTeX.layout(tex, { measureText = zeroMeasure }).box)}`
		return TextService:FilterStringAsync(text, userId):GetNonChatStringForBroadcastAsync() == text
	end)
	return ok and unchanged
end

submitFormula.OnServerEvent:Connect(function(player: Player, tex: unknown)
	if type(tex) ~= "string" or #tex == 0 or #tex > MAX_LENGTH or not string.find(tex, "%S") then
		return
	end

	local now = os.clock()
	local last = lastSubmit[player.UserId]
	if last and now - last < COOLDOWN_SECONDS then
		return
	end
	lastSubmit[player.UserId] = now

	if passesFilter(tex, player.UserId) then
		showFormula:FireAllClients(tex)
	end
end)
```

Each server keeps its own `lastSubmit`, so the cooldown starts afresh for a player who moves to another server.

Note: in Roblox Studio, `TextService:FilterStringAsync()` returns the input string unchanged; test real filtering behavior in a published experience.

## Reference client script

Pair the server `Script` above with a `LocalScript` that previews the author's own typing locally, ignores clicks during the cooldown, and replaces the formula on the shared board when `ShowFormula` fires.
Call `bindFormulaBoard` with five UI objects of your own.
It returns a function: call that one when you destroy the objects.
The script remembers when the last formula was sent, so it shouldn't start again on every respawn: put it in `StarterPlayerScripts`, or in a `ScreenGui` whose `ResetOnSpawn` is off.
It can't know what a player sent before leaving and joining again; the server does, and drops a formula that comes too early.
[`examples/PlayerFormulaBoardClient.luau`](../examples/PlayerFormulaBoardClient.luau) is a full version, with the countdown in the button's label:

```luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RhoTeX = require(ReplicatedStorage.RhoTeX)

-- Two more than on the server. Its cooldown starts when a formula arrives, and the next one may be on its way for less
-- time. What comes too early is dropped.
local COOLDOWN_SECONDS = 62
local MAX_LENGTH = 200

local submitFormula = ReplicatedStorage:WaitForChild("SubmitFormula") :: RemoteEvent
local showFormula = ReplicatedStorage:WaitForChild("ShowFormula") :: RemoteEvent
local lastSentAt: number? = nil -- out here, because a board that is built again still has to wait

local function bindFormulaBoard(
	input: TextBox,
	submitButton: TextButton,
	previewStage: Frame,
	boardStage: Frame,
	statusLabel: TextLabel
): () -> ()
	-- Shows one formula at a time. Drawing can wait for a font, so an older formula can finish after a newer one.
	local function makeSlot(stage: Frame): (tex: string) -> RhoTeX.View?
		local current: RhoTeX.View? = nil
		local newest = 0

		return function(tex)
			newest += 1
			local call = newest
			local view = RhoTeX.render(stage, tex, { fontSize = 30, color = Color3.new(1, 1, 1) })
			if call ~= newest then
				view:unmount()
				return nil
			end

			if current then
				current:unmount()
			end
			current = view
			view.root.AnchorPoint = Vector2.new(0.5, 0.5)
			view.root.Position = UDim2.fromScale(0.5, 0.5)
			return view
		end
	end

	local showPreview = makeSlot(previewStage)
	local showOnBoard = makeSlot(boardStage)
	local timesSent = 0

	input:GetPropertyChangedSignal("Text"):Connect(function()
		local sentBefore = timesSent
		local view = showPreview(input.Text)
		-- If this formula was sent while its font loaded, the label already says so.
		if view and timesSent == sentBefore then
			statusLabel.Text = view.errors[1] or "Local preview only until submitted."
		end
	end)

	submitButton.Activated:Connect(function()
		local tex = input.Text
		local now = os.clock()
		if #tex == 0 or #tex > MAX_LENGTH or not string.find(tex, "%S") then
			return
		end
		if lastSentAt and now - lastSentAt < COOLDOWN_SECONDS then
			return
		end
		lastSentAt = now
		timesSent += 1
		submitFormula:FireServer(tex)
		statusLabel.Text = "Sent. The board shows it if the server accepts it."
	end)

	-- The connections above end when their objects are destroyed. This one doesn't.
	local connection = showFormula.OnClientEvent:Connect(function(tex: unknown)
		if type(tex) == "string" and showOnBoard(tex) then
			statusLabel.Text = "Board updated."
		end
	end)
	return function()
		connection:Disconnect()
	end
end
```

Runnable client and server modules (wired into `examples.project.json`): [`examples/PlayerFormulaBoardServer.luau`](../examples/PlayerFormulaBoardServer.luau) and [`examples/PlayerFormulaBoardClient.luau`](../examples/PlayerFormulaBoardClient.luau).

## Primary Roblox references

- [Text filtering](https://create.roblox.com/docs/ui/text-filtering)
- [Temporary text limits](https://create.roblox.com/docs/ui/temporary-limits)
- [Chat system guidelines](https://create.roblox.com/docs/chat/guidelines)
