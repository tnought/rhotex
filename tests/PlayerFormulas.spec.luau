--!strict
-- Which formulas examples/PlayerFormulaBoardServer.luau shows to everyone, and what it reads from them for Roblox's filter.

local PlayerFormulaBoardServer = require("../examples/PlayerFormulaBoardServer")
local RhoTeX = require("../src")

local passed = 0
local failed = 0
local failures: { string } = {}

local function assertEq(actual: any, expected: any, label: string)
	if actual ~= expected then
		error(string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual)), 2)
	end
end

local function runTest(name: string, fn: () -> ())
	local ok, err = pcall(fn :: () -> ...any)
	if ok then
		passed += 1
	else
		failed += 1
		table.insert(failures, string.format("[FAIL] %s -> %s", name, tostring(err)))
	end
end

local function zeroMeasure()
	return { width = 0, height = 0 }
end

local function checkText(tex: string, text: string)
	local view = RhoTeX.render(Instance.new("Folder"), tex, { measureText = zeroMeasure })
	assertEq(PlayerFormulaBoardServer.drawnText(view.box), text, tex)
	view:unmount()
end

runTest("player formulas: a word that is split up is whole again", function()
	checkText("b{}a{}d", "bad")
	checkText("\\mathrm{b}\\frac{a}{d}", "bad")
	checkText("b\\badcommand{a}d", "b\\badcommand{a}d")
end)

runTest("player formulas: a sign that is drawn in parts is one character", function()
	checkText("a \\iint b", "a∬b")
	checkText("x' \\oint \\ddots", "x′∮⋱")
	checkText("\\left\\| \\frac{a}{b} \\right]", "‖ab]")
	checkText("\\sqrt{x} \\bigl( y", "√x(y")
end)

local USER = 7

local function noTimePasses(): number
	return 0
end

runTest("player formulas: the filter reads the source and the drawn text in one call", function()
	local calls: { string } = {}
	local mayShow = PlayerFormulaBoardServer.createGate(function(text: string, userId: number)
		table.insert(calls, `{userId}: {text}`)
		return text
	end, noTimePasses)
	assertEq(mayShow(USER, "b{}a{}d"), true, "a formula that the filter leaves alone")
	assertEq(table.concat(calls, "; "), "7: b{}a{}d bad", "calls")
end)

runTest("player formulas: nobody sees one that the filter changes or can't read", function()
	local blocked: { [string]: string } = { ["b{}a{}d"] = "bad", ["\\alpha"] = "alpha" }
	for tex, word in blocked do
		local mayShow = PlayerFormulaBoardServer.createGate(function(text: string)
			return (string.gsub(text, word, "####"))
		end, noTimePasses)
		assertEq(mayShow(USER, tex), false, tex)
	end
	local mayShow = PlayerFormulaBoardServer.createGate(function(): string
		error("the filter can't be reached")
	end, noTimePasses)
	assertEq(mayShow(USER, "x"), false, "a filter that fails")
end)

runTest("player formulas: a player has one a minute, whatever becomes of it", function()
	local now = 100
	local calls = 0
	local meanwhile: boolean? = nil
	local mayShow: (userId: number, tex: unknown) -> boolean
	mayShow = PlayerFormulaBoardServer.createGate(function(text: string)
		calls += 1
		if calls == 1 then
			meanwhile = mayShow(USER, "y")
			return "####"
		end
		return text
	end, function()
		return now
	end)
	assertEq(mayShow(USER, "x"), false, "changed by the filter")
	assertEq(meanwhile, false, "another one while the filter still reads")
	now += 59.5
	assertEq(mayShow(USER, "x"), false, "too soon, even if the player left and came back")
	assertEq(mayShow(USER + 1, "x"), true, "another player")
	now += 0.5
	assertEq(mayShow(USER, "x"), true, "a minute later")
	assertEq(calls, 3, "calls")
end)

runTest("player formulas: what is no formula isn't filtered, and costs nobody their minute", function()
	local calls = 0
	local mayShow = PlayerFormulaBoardServer.createGate(function(text: string)
		calls += 1
		return text
	end, noTimePasses)
	assertEq(mayShow(USER, nil), false, "nothing")
	for _, tex in { "", " \n\t", string.rep("x", 201), 5, true, {} } :: { any } do
		assertEq(mayShow(USER, tex), false, `{typeof(tex)} "{tex}"`)
	end
	assertEq(calls, 0, "calls")
	assertEq(mayShow(USER, string.rep("x", 200)), true, "the longest")
end)

-- Only the stand-ins outside Studio let a spec send a formula as a player. Their filter blocks "bad".
if not game:GetService("RunService"):IsStudio() then
	runTest(
		"player formulas: the server shows everyone what the filter leaves alone, once a minute",
		function()
			local remotes: { [string]: RemoteEvent } = {}
			for _, name in { "SubmitFormula", "ShowFormula" } do
				local remote = Instance.new("RemoteEvent")
				remote.Name = name
				remote.Parent = game:GetService("ReplicatedStorage")
				remotes[name] = remote
			end
			local shown: { string } = {}
			remotes.ShowFormula.OnClientEvent:Connect(function(tex: string)
				table.insert(shown, tex)
			end)
			local now = 0
			local library = os :: any
			local clock = library.clock
			library.clock = function(): number
				return now
			end

			local stop = PlayerFormulaBoardServer.start()
			for _, case in
				{ { 0, "b{}a{}d" }, { 60, "x" }, { 61, "too soon" }, { 120, "y" }, { 180, "stopped" } } :: { { any } }
			do
				now = case[1]
				if now == 180 then
					stop()
				end
				remotes.SubmitFormula:FireServer(case[2])
			end
			library.clock = clock
			for _, remote in remotes do
				remote:Destroy()
			end
			assertEq(table.concat(shown, ", "), "x, y", "what everyone saw")
		end
	)
end

print(string.format("PlayerFormulas.spec: %d passed, %d failed", passed, failed))
for _, msg in ipairs(failures) do
	warn(msg)
end

return {
	passed = passed,
	failed = failed,
	failures = failures,
}
