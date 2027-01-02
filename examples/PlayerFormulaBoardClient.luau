--!strict
-- Client companion to PlayerFormulaBoardServer:
-- - Local preview updates immediately and surfaces `view.errors` (visible only to the author), and says when a
--   command isn't supported and will be shown as it was typed.
-- - The button counts down after each formula that was sent (server still enforces the real gate).
-- - Broadcasts from `ShowFormula` cleanly replace the formula on the shared board (see FormulaSlot.luau).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RhoTeX = require("../src")
local formulaSlot = require("./FormulaSlot")

-- Two more than on the server. Its cooldown starts when a formula arrives, and the next one may be on its way for less
-- time. What comes too early is dropped.
local COOLDOWN_SECONDS = 62
local MAX_LENGTH = 200

local PlayerFormulaBoardClient = {}

-- Out here, because a board that is closed and opened again still has to wait. What was sent before the player left and
-- joined again is known only to the server, which drops a formula that comes too early.
local lastSentAt: number? = nil

local function cooldownLeft(): number
	return if lastSentAt then lastSentAt + COOLDOWN_SECONDS - os.clock() else 0
end

-- True if a part of the formula isn't supported. Such a part is no error: it is drawn as it was typed.
local function hasUnsupported(box: RhoTeX.Box): boolean
	if box.kind == "Fallback" then
		return true
	end
	for _, child in ipairs(box.children or {}) do
		if hasUnsupported(child) then
			return true
		end
	end
	return false
end

function PlayerFormulaBoardClient.mount(container: Instance): () -> ()
	local submitFormula = ReplicatedStorage:WaitForChild("SubmitFormula") :: RemoteEvent
	local showFormula = ReplicatedStorage:WaitForChild("ShowFormula") :: RemoteEvent

	local root = Instance.new("ScrollingFrame")
	root.Name = "PlayerFormulaBoard"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundColor3 = Color3.fromRGB(18, 20, 26)
	root.BorderSizePixel = 0
	root.AutomaticCanvasSize = Enum.AutomaticSize.Y
	root.CanvasSize = UDim2.new()
	root.ScrollBarThickness = 6
	root.Parent = container

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 18)
	padding.PaddingBottom = UDim.new(0, 18)
	padding.PaddingLeft = UDim.new(0, 18)
	padding.PaddingRight = UDim.new(0, 18)
	padding.Parent = root

	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 12)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = root

	local input = Instance.new("TextBox")
	input.LayoutOrder = 1
	input.Size = UDim2.new(1, 0, 0, 40)
	input.BackgroundColor3 = Color3.fromRGB(32, 36, 46)
	input.BorderSizePixel = 0
	input.ClearTextOnFocus = false
	input.ClipsDescendants = true -- keeps long source code inside; it scrolls with the cursor
	input.FontFace = Font.fromEnum(Enum.Font.RobotoMono)
	input.TextSize = 15
	input.TextColor3 = Color3.fromRGB(240, 244, 250)
	input.Text = [[\sin^2\theta + \cos^2\theta = 1]]
	input.TextXAlignment = Enum.TextXAlignment.Left
	input.Parent = root

	local inputCorner = Instance.new("UICorner")
	inputCorner.CornerRadius = UDim.new(0, 8)
	inputCorner.Parent = input

	local inputPad = Instance.new("UIPadding")
	inputPad.PaddingLeft = UDim.new(0, 10)
	inputPad.PaddingRight = UDim.new(0, 10)
	inputPad.Parent = input

	local submitButton = Instance.new("TextButton")
	submitButton.LayoutOrder = 2
	submitButton.Size = UDim2.fromOffset(180, 34)
	submitButton.BackgroundColor3 = Color3.fromRGB(52, 118, 226)
	submitButton.BorderSizePixel = 0
	submitButton.FontFace = Font.fromEnum(Enum.Font.SourceSansBold)
	submitButton.TextSize = 15
	submitButton.TextColor3 = Color3.new(1, 1, 1)
	submitButton.Text = "Submit to board"
	submitButton.AutoLocalize = false
	submitButton.Parent = root

	local btnCorner = Instance.new("UICorner")
	btnCorner.CornerRadius = UDim.new(0, 6)
	btnCorner.Parent = submitButton

	local statusLabel = Instance.new("TextLabel")
	statusLabel.LayoutOrder = 3
	statusLabel.Size = UDim2.new(1, 0, 0, 30) -- room for two lines, which the longer messages need on a phone
	statusLabel.BackgroundTransparency = 1
	statusLabel.FontFace = Font.fromEnum(Enum.Font.SourceSans)
	statusLabel.TextSize = 14
	statusLabel.TextWrapped = true
	statusLabel.TextColor3 = Color3.fromRGB(168, 178, 198)
	statusLabel.TextXAlignment = Enum.TextXAlignment.Left
	statusLabel.Text = "Local preview only until submitted (server enforces filtering + 60s cooldown)."
	statusLabel.AutoLocalize = false
	statusLabel.Parent = root

	local function makePanel(order: number, title: string): (Frame, Frame)
		local panel = Instance.new("Frame")
		panel.LayoutOrder = order
		panel.Size = UDim2.new(1, 0, 0, 126)
		panel.BackgroundColor3 = Color3.fromRGB(28, 32, 42)
		panel.BorderSizePixel = 0
		panel.Parent = root

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 8)
		corner.Parent = panel

		local label = Instance.new("TextLabel")
		label.Text = title
		label.FontFace = Font.fromEnum(Enum.Font.SourceSansSemibold)
		label.TextSize = 13
		label.TextColor3 = Color3.fromRGB(154, 165, 186)
		label.BackgroundTransparency = 1
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.Position = UDim2.fromOffset(14, 8)
		label.Size = UDim2.new(1, -28, 0, 18)
		label.AutoLocalize = false
		label.Parent = panel

		local stage = Instance.new("Frame")
		stage.BackgroundTransparency = 1
		stage.Position = UDim2.fromOffset(14, 30)
		stage.Size = UDim2.new(1, -28, 1, -38)
		stage.ClipsDescendants = true
		stage.Parent = panel

		return panel, stage
	end

	local _, previewStage = makePanel(4, "Local preview (only you see this)")
	local _, boardStage = makePanel(5, "Shared board (server-filtered broadcast)")

	local ink = Color3.fromRGB(240, 244, 252)
	local preview = formulaSlot(previewStage, { fontSize = 30, color = ink })
	local board = formulaSlot(boardStage, { fontSize = 30, color = ink })
	local timesSent = 0

	local function updatePreview()
		local sentBefore = timesSent
		local view = preview.show(input.Text)
		if not view or timesSent ~= sentBefore then
			return -- a newer formula has taken its place, or this one was sent while its font loaded
		end
		if #view.errors > 0 then
			statusLabel.TextColor3 = Color3.fromRGB(255, 168, 120)
			statusLabel.Text = view.errors[1]
		elseif #input.Text > MAX_LENGTH then
			statusLabel.TextColor3 = Color3.fromRGB(255, 168, 120)
			statusLabel.Text = `Too long ({#input.Text}/{MAX_LENGTH} bytes)`
		elseif not string.find(input.Text, "%S") then
			statusLabel.TextColor3 = Color3.fromRGB(168, 178, 198)
			statusLabel.Text = "Type a formula to submit."
		elseif hasUnsupported(view.box) then
			statusLabel.TextColor3 = Color3.fromRGB(240, 208, 120)
			statusLabel.Text = "No errors. A command that isn't supported is shown as typed."
		else
			statusLabel.TextColor3 = Color3.fromRGB(168, 178, 198)
			statusLabel.Text = "No errors."
		end
	end

	-- Drawing can wait for a font, and nobody should have to wait for that to type or to submit.
	task.spawn(updatePreview)
	local textConn = input:GetPropertyChangedSignal("Text"):Connect(updatePreview)

	local function updateButton()
		local left = math.ceil(cooldownLeft())
		if left > 0 then
			submitButton.Text = `Cooldown ({left}s)`
			submitButton.BackgroundColor3 = Color3.fromRGB(64, 70, 86)
		else
			submitButton.Text = "Submit to board"
			submitButton.BackgroundColor3 = Color3.fromRGB(52, 118, 226)
		end
	end
	task.spawn(function()
		while root.Parent do
			updateButton()
			task.wait(0.25) -- more often than once a second, so that the countdown skips no number
		end
	end)

	local submitConn = submitButton.Activated:Connect(function()
		local tex = input.Text
		if #tex == 0 or #tex > MAX_LENGTH or not string.find(tex, "%S") or cooldownLeft() > 0 then
			return
		end
		lastSentAt = os.clock()
		timesSent += 1
		submitFormula:FireServer(tex)
		updateButton()
		statusLabel.TextColor3 = Color3.fromRGB(140, 196, 255)
		statusLabel.Text = "Sent. The board shows it if the server accepts it."
	end)

	local showConn = showFormula.OnClientEvent:Connect(function(tex: unknown)
		if type(tex) == "string" and board.show(tex) then
			statusLabel.TextColor3 = Color3.fromRGB(122, 210, 152)
			statusLabel.Text = "Board updated."
		end
	end)

	return function()
		textConn:Disconnect()
		submitConn:Disconnect()
		showConn:Disconnect()
		preview.clear()
		board.clear()
		root:Destroy()
	end
end

return PlayerFormulaBoardClient
