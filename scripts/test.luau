--!strict
-- Runs every tests/*.spec.luau without Studio and exits non-zero if anything fails.
-- Usage: lune run scripts/test              (all specs)
--        lune run scripts/test MathLayout   (specs whose file name contains "MathLayout")
--
-- Modules are loaded with Roblox's require rules ("@self/", "./", "../") and with Roblox datatypes as
-- globals, so src/ and tests/ run here unchanged. Behaviour that needs a real client, such as text
-- measurement and drawing, still has to be checked in Studio.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox") :: any

local ROBLOX_GLOBALS: { [string]: any } = {
	Color3 = roblox.Color3,
	Enum = roblox.Enum,
	Font = roblox.Font,
	Instance = roblox.Instance,
	Rect = roblox.Rect,
	UDim = roblox.UDim,
	UDim2 = roblox.UDim2,
	Vector2 = roblox.Vector2,
	game = roblox.Instance.new("DataModel"),
}

-- Lune has Path2D without its points, and UI objects without their signals and their size on screen. These stand in
-- for them, so that the renderer's spec can read the points back and say how large an object is on screen. What Roblox
-- draws then can only be seen in Studio.
ROBLOX_GLOBALS.Path2DControlPoint = {
	new = function(position: any, leftTangent: any, rightTangent: any): any
		return { Position = position, LeftTangent = leftTangent, RightTangent = rightTangent }
	end,
}
local drawnPaths: { { path: any, points: { any } } } = {}
roblox.implementMethod("Path2D", "SetControlPoints", function(path: any, points: { any })
	table.insert(drawnPaths, { path = path, points = points })
end)
roblox.implementMethod("Path2D", "GetControlPoints", function(path: any): { any }
	-- Lune hands out a new object for the same instance each time, so it can't be a table key.
	for _, drawn in drawnPaths do
		if drawn.path == path then
			return drawn.points
		end
	end
	return {}
end)
-- A connected function names its object by a number, and doesn't hold it: a spec looks at what the functions themselves
-- keep in memory.
local connected: { { object: number, event: string, run: (...any) -> () } } = {}
local lastNumber = 0
local function numberOf(object: any): number
	local number = object:GetAttribute("StandInNumber")
	if not number then
		lastNumber += 1
		number = lastNumber
		object:SetAttribute("StandInNumber", number)
	end
	return number
end
local function signalOf(object: any, event: string): any
	local number = numberOf(object)
	return {
		Connect = function(_signal: any, run: (...any) -> ()): any
			local connection = { object = number, event = event, run = run }
			table.insert(connected, connection)
			return {
				Disconnect = function()
					local index = table.find(connected, connection)
					if index then
						table.remove(connected, index)
					end
				end,
			}
		end,
	}
end
local function fire(object: any, event: string, ...: any)
	local number = numberOf(object)
	for _, connection in table.clone(connected) do
		if connection.object == number and connection.event == event then
			connection.run(...)
		end
	end
end
roblox.implementMethod("GuiObject", "GetPropertyChangedSignal", signalOf)
-- Roblox has no such method: there, only the screen sets this size.
roblox.implementMethod("GuiObject", "SetAbsoluteSize", function(object: any, size: any)
	object.AbsoluteSize = size
	fire(object, "AbsoluteSize")
end)
roblox.implementMethod("RunService", "IsStudio", function(): boolean
	return false
end)
for _, class in { "Frame", "TextLabel" } do
	roblox.implementProperty(class, "Destroying", function(): any
		return { Once = function() end }
	end, function() end)
end
-- A server with one player in it, for the example that shows players' formulas to everyone. What one side sends reaches
-- the other at once. The filter blocks one word, and like Roblox's it fails if the author isn't in the server.
local PLAYER = { UserId = 7 }
roblox.implementMethod("Instance", "WaitForChild", function(parent: any, name: string): any
	return parent:FindFirstChild(name)
end)
for _, event in { "OnServerEvent", "OnClientEvent" } do
	roblox.implementProperty("RemoteEvent", event, function(remote: any): any
		return signalOf(remote, event)
	end, function() end)
end
roblox.implementMethod("RemoteEvent", "FireServer", function(remote: any, ...: any)
	fire(remote, "OnServerEvent", PLAYER, ...)
end)
roblox.implementMethod("RemoteEvent", "FireAllClients", function(remote: any, ...: any)
	fire(remote, "OnClientEvent", ...)
end)
roblox.implementMethod(
	"TextService",
	"FilterStringAsync",
	function(_service: any, text: string, userId: number): any
		if userId ~= PLAYER.UserId then
			error("the author isn't in this server")
		end
		return {
			GetNonChatStringForBroadcastAsync = function(): string
				return (string.gsub(text, "bad", "###"))
			end,
		}
	end
)
ROBLOX_GLOBALS.os = table.clone(os) -- so that a spec can set the clock
ROBLOX_GLOBALS.Instance = {
	new = function(class: string): any
		local object = roblox.Instance.new(class)
		if object:IsA("GuiObject") then
			object.AbsoluteSize = roblox.Vector2.new(400, 100)
		end
		return object
	end,
}

local function parentOf(path: string): string
	return string.match(path, "^(.*)/[^/]+$") or "."
end

local function join(folder: string, name: string): string
	return if folder == "." then name else folder .. "/" .. name
end

-- Finds the file a require points at. As in Roblox, init.luau stands for its folder: "./" looks beside
-- that folder and "@self/" looks inside it.
local function resolveRequire(fromFile: string, target: string): string
	local isInit = string.match(fromFile, "init%.luau$") ~= nil
	local folder = parentOf(fromFile)
	local rest: string

	if string.sub(target, 1, 6) == "@self/" then
		folder = if isInit then folder else string.gsub(fromFile, "%.luau$", "")
		rest = string.sub(target, 7)
	elseif string.sub(target, 1, 2) == "./" or string.sub(target, 1, 3) == "../" then
		folder = if isInit then parentOf(folder) else folder
		rest = target
	else
		error(`require("{target}") in {fromFile} must start with "./", "../" or "@self/"`, 0)
	end

	for part in string.gmatch(rest, "[^/]+") do
		if part == ".." then
			folder = parentOf(folder)
		elseif part ~= "." then
			folder = join(folder, part)
		end
	end

	for _, candidate in { folder .. ".luau", folder .. "/init.luau" } do
		if fs.isFile(candidate) then
			return candidate
		end
	end
	error(`require("{target}") in {fromFile} found no file at {folder}.luau`, 0)
end

local function createLoader(): (path: string) -> any
	local loaded: { [string]: { value: any } } = {}
	local loading: { [string]: boolean } = {}

	local function load(path: string): any
		local entry = loaded[path]
		if entry ~= nil then
			return entry.value
		end
		if loading[path] then
			error(`{path} requires itself through another module`, 0)
		end

		loading[path] = true
		local environment = table.clone(ROBLOX_GLOBALS)
		environment.require = function(target: string): any
			return load(resolveRequire(path, target))
		end
		-- Optimized as in a live game, where a small function can become part of its caller and change the error level.
		local bytecode = luau.compile(fs.readFile(path), { optimizationLevel = 2, debugLevel = 1 })
		local value = luau.load(bytecode, { debugName = path, environment = environment })()
		loading[path] = nil
		loaded[path] = { value = value }
		return value
	end

	return load
end

local filter: string? = process.args[1]
local passed, failed = 0, 0

local files = fs.readDir("tests")
table.sort(files)
for _, file in files do
	if string.match(file, "%.spec%.luau$") == nil then
		failed += 1
		print(`[FAIL] tests/{file} isn't named *.spec.luau, so it would never run`)
	elseif filter == nil or string.find(file, filter, 1, true) ~= nil then
		-- Each spec gets fresh modules, so no spec can depend on what another one left behind.
		local ok, result = pcall(createLoader(), "tests/" .. file)
		if not ok then
			failed += 1
			print(`[FAIL] tests/{file} stopped early: {result}`)
		elseif
			type(result) ~= "table"
			or type(result.passed) ~= "number"
			or type(result.failed) ~= "number"
		then
			failed += 1
			print(`[FAIL] tests/{file} didn't return its passed and failed counts`)
		elseif result.passed + result.failed == 0 then
			failed += 1
			print(`[FAIL] tests/{file} ran no tests`)
		else
			passed += result.passed
			failed += result.failed
		end
	end
end

if passed + failed == 0 then
	failed += 1
	print(`[FAIL] no specs ran{if filter ~= nil then ` (nothing matches "{filter}")` else ""}`)
end

print(`Total: {passed} passed, {failed} failed`)
process.exit(if failed > 0 then 1 else 0)
