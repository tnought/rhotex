--!strict
-- Client companion to PlayerFormulaBoardServer:
-- - Local preview updates immediately and surfaces `view.errors` (visible only to the author).
-- - Submit enforces a matching 60-second client UI cooldown (server still enforces the real gate).
-- - Broadcasts from `ShowFormula` cleanly replace the shared board via `view:unmount()`.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RhoTeX = require("../src")
local fitFormula = require("./FitFormula")

local COOLDOWN_SECONDS = 60
local MAX_LENGTH = 200

local PlayerFormulaBoardClient = {}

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

	local controls = Instance.new("Frame")
	controls.LayoutOrder = 2
	controls.BackgroundTransparency = 1
	controls.Size = UDim2.new(1, 0, 0, 34)
	controls.Parent = root

	local submitButton = Instance.new("TextButton")
	submitButton.Size = UDim2.fromOffset(180, 34)
	submitButton.BackgroundColor3 = Color3.fromRGB(52, 118, 226)
	submitButton.BorderSizePixel = 0
	submitButton.FontFace = Font.fromEnum(Enum.Font.SourceSansBold)
	submitButton.TextSize = 15
	submitButton.TextColor3 = Color3.new(1, 1, 1)
	submitButton.Text = "Submit to board"
	submitButton.AutoLocalize = false
	submitButton.Parent = controls

	local btnCorner = Instance.new("UICorner")
	btnCorner.CornerRadius = UDim.new(0, 6)
	btnCorner.Parent = submitButton

	local statusLabel = Instance.new("TextLabel")
	statusLabel.Position = UDim2.fromOffset(194, 0)
	statusLabel.Size = UDim2.new(1, -194, 1, 0)
	statusLabel.BackgroundTransparency = 1
	statusLabel.FontFace = Font.fromEnum(Enum.Font.SourceSans)
	statusLabel.TextSize = 14
	statusLabel.TextWrapped = true
	statusLabel.TextColor3 = Color3.fromRGB(168, 178, 198)
	statusLabel.TextXAlignment = Enum.TextXAlignment.Left
	statusLabel.Text = "Local preview only until submitted (server enforces filtering + 60s cooldown)."
	statusLabel.AutoLocalize = false
	statusLabel.Parent = controls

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

	local _, previewStage = makePanel(3, "Local preview (only you see this)")
	local _, boardStage = makePanel(4, "Shared board (server-filtered broadcast)")

	local previewView: RhoTeX.View? = nil
	local boardView: RhoTeX.View? = nil
	local lastSentAt: number? = nil
	local alive = true

	local function renderInto(stage: Frame, tex: string, previous: RhoTeX.View?): RhoTeX.View
		if previous then
			previous:unmount()
		end
		local view = RhoTeX.render(stage, tex, {
			fontSize = 30,
			color = Color3.fromRGB(240, 244, 252),
		})
		fitFormula(view)
		return view
	end

	local function updatePreview()
		previewView = renderInto(previewStage, input.Text, previewView)
		if previewView and #previewView.errors > 0 then
			statusLabel.TextColor3 = Color3.fromRGB(255, 168, 120)
			statusLabel.Text = previewView.errors[1]
		elseif #input.Text > MAX_LENGTH then
			statusLabel.TextColor3 = Color3.fromRGB(255, 168, 120)
			statusLabel.Text = `Too long ({#input.Text}/{MAX_LENGTH} bytes)`
		else
			statusLabel.TextColor3 = Color3.fromRGB(168, 178, 198)
			statusLabel.Text = "Ready to submit."
		end
	end

	updatePreview()

	local textConn = input:GetPropertyChangedSignal("Text"):Connect(updatePreview)

	local submitConn = submitButton.Activated:Connect(function()
		local tex = input.Text
		if #tex == 0 or #tex > MAX_LENGTH or not string.find(tex, "%S") then
			return
		end
		local now = os.clock()
		if lastSentAt and now - lastSentAt < COOLDOWN_SECONDS then
			return
		end

		local sentAt = now
		lastSentAt = sentAt
		submitFormula:FireServer(tex)
		statusLabel.TextColor3 = Color3.fromRGB(140, 196, 255)
		statusLabel.Text = "Sent to server for filtering..."

		task.spawn(function()
			while alive do
				local remaining = math.ceil(COOLDOWN_SECONDS - (os.clock() - sentAt))
				if remaining <= 0 then
					submitButton.Text = "Submit to board"
					submitButton.BackgroundColor3 = Color3.fromRGB(52, 118, 226)
					break
				end
				submitButton.Text = `Cooldown ({remaining}s)`
				submitButton.BackgroundColor3 = Color3.fromRGB(64, 70, 86)
				task.wait(1)
			end
		end)
	end)

	local showConn = showFormula.OnClientEvent:Connect(function(tex: unknown)
		if type(tex) ~= "string" then
			return
		end
		boardView = renderInto(boardStage, tex, boardView)
		statusLabel.TextColor3 = Color3.fromRGB(122, 210, 152)
		statusLabel.Text = "Board updated."
	end)

	return function()
		alive = false
		textConn:Disconnect()
		submitConn:Disconnect()
		showConn:Disconnect()
		if previewView then
			previewView:unmount()
			previewView = nil
		end
		if boardView then
			boardView:unmount()
			boardView = nil
		end
		root:Destroy()
	end
end

return PlayerFormulaBoardClient
