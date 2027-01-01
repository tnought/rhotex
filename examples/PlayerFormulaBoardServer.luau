--!strict
-- Server-side filtering and rate limiting for player-submitted formulas.
-- Matches docs/player-input-safety.md: filters raw TeX and extracted drawn text together
-- in one TextService:FilterStringAsync call and enforces a 60-second per-player cooldown.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")

local RhoTeX = require("../src")

local COOLDOWN_SECONDS = 60
local MAX_LENGTH = 200

local PlayerFormulaBoardServer = {}

-- Avoids server-side font measurement when extracting text for filtering.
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
PlayerFormulaBoardServer.drawnText = drawnText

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

function PlayerFormulaBoardServer.start(): () -> ()
	local submitFormula = ReplicatedStorage:WaitForChild("SubmitFormula") :: RemoteEvent
	local showFormula = ReplicatedStorage:WaitForChild("ShowFormula") :: RemoteEvent
	local lastSubmit: { [Player]: number } = {}

	local submitConn = submitFormula.OnServerEvent:Connect(function(player: Player, tex: unknown)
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

	local removingConn = Players.PlayerRemoving:Connect(function(player)
		lastSubmit[player] = nil
	end)

	return function()
		submitConn:Disconnect()
		removingConn:Disconnect()
		table.clear(lastSubmit)
	end
end

return PlayerFormulaBoardServer
