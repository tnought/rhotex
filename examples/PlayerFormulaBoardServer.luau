--!strict
-- Server-side filtering and rate limiting for player-submitted formulas.
-- Matches docs/player-input-safety.md: filters raw TeX and extracted drawn text together
-- in one TextService:FilterStringAsync call and enforces a 60-second per-player cooldown.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")

local RhoTeX = require("../src")

local COOLDOWN_SECONDS = 60
local MAX_LENGTH = 200

local PlayerFormulaBoardServer = {}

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
PlayerFormulaBoardServer.drawnText = drawnText

-- Returns the function that decides, for each submission, whether everyone may see it. `filter` gives back what players
-- may read of a text. If that isn't the whole text, or if the filter fails, the formula is shown to nobody.
function PlayerFormulaBoardServer.createGate(
	filter: (text: string, userId: number) -> string,
	clock: () -> number
): (userId: number, tex: unknown) -> boolean
	-- By UserId, and kept when a player leaves: whoever joins again still has to wait.
	local lastSubmit: { [number]: number } = {}

	return function(userId, tex)
		if type(tex) ~= "string" or #tex == 0 or #tex > MAX_LENGTH or not string.find(tex, "%S") then
			return false
		end

		local now = clock()
		local last = lastSubmit[userId]
		if last and now - last < COOLDOWN_SECONDS then
			return false
		end
		lastSubmit[userId] = now

		local ok, unchanged = pcall(function()
			-- The source and the drawn text in one call, so each submission counts once.
			local text = `{tex} {drawnText(RhoTeX.layout(tex, { measureText = zeroMeasure }).box)}`
			return filter(text, userId) == text
		end)
		return ok and unchanged
	end
end

local function filterForEveryone(text: string, userId: number): string
	return TextService:FilterStringAsync(text, userId):GetNonChatStringForBroadcastAsync()
end

function PlayerFormulaBoardServer.start(): () -> ()
	local submitFormula = ReplicatedStorage:WaitForChild("SubmitFormula") :: RemoteEvent
	local showFormula = ReplicatedStorage:WaitForChild("ShowFormula") :: RemoteEvent
	local mayShow = PlayerFormulaBoardServer.createGate(filterForEveryone, os.clock)

	local submitConn = submitFormula.OnServerEvent:Connect(function(player: Player, tex: unknown)
		if mayShow(player.UserId, tex) then
			showFormula:FireAllClients(tex)
		end
	end)

	return function()
		submitConn:Disconnect()
	end
end

return PlayerFormulaBoardServer
