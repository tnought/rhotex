--!strict
-- What examples/PlayerFormulaBoardServer.luau reads from a formula before it asks Roblox's text filter.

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

print(string.format("PlayerFormulas.spec: %d passed, %d failed", passed, failed))
for _, msg in ipairs(failures) do
	warn(msg)
end

return {
	passed = passed,
	failed = failed,
	failures = failures,
}
