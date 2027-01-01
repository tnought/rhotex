--!strict
-- The formulas in examples/: the numbers in them are right, and none of them falls back to raw code. And the helper
-- for formulas that change.

local FormulaGallery = require("../examples/FormulaGallery")
local formulaSlot = require("../examples/FormulaSlot")
local GameScreens = require("../examples/GameScreens")
local MathLayout = require("../src/MathLayout")
local MathParser = require("../src/MathParser")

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

local function checkDrawn(tex: string)
	local parsed = MathParser.parse(tex)
	assertEq(table.concat(parsed.errors, "; "), "", "errors in " .. tex)
	local function visit(box: MathLayout.Box)
		assertEq(box.kind == "Fallback", false, "raw code in " .. tex)
		for _, child in ipairs(box.children or {}) do
			visit(child)
		end
	end
	visit(MathLayout.layout(parsed.ast, {
		measureText = function(text, _font, size)
			return { width = #text * size / 2, height = size }
		end,
	}))
end

runTest("gallery: every formula is drawn", function()
	for _, set in { FormulaGallery.CLASSIC_FORMULAS, FormulaGallery.GAME_FORMULAS } do
		for _, entry in set do
			checkDrawn(entry.tex)
		end
	end
end)

runTest("game screens: the numbers add up", function()
	local damage = [[\left\lfloor 80 \times \frac{100}{100 + 40} \right\rfloor = 57]]
	assertEq(GameScreens.damage(40), damage, "damage")
	assertEq(GameScreens.price(1), [[\sum_{k=0}^{0} 50 \times 1.15^{k} \approx 50]], "price of one level")
	assertEq(GameScreens.price(25), [[\sum_{k=0}^{24} 50 \times 1.15^{k} \approx 10{,}640]], "price of 25")
	assertEq(string.match(GameScreens.price(100), "approx (.*)$"), "391{,}437{,}484", "price of 100")
	assertEq(string.match(GameScreens.petOdds(300), "approx (.*)$"), "78\\%", "pet odds")
	local turned = [[\begin{pmatrix} 0.87 & -0.50 \\ 0.50 & 0.87 \end{pmatrix}]]
	assertEq(GameScreens.rotation(30), turned, "rotation")
end)

runTest("game screens: every step of every button is drawn", function()
	for step = 1, 24 do
		checkDrawn(GameScreens.damage(step * 20))
		checkDrawn(GameScreens.price(step * 25))
		checkDrawn(GameScreens.petOdds(step * 100))
		local rotation = GameScreens.rotation(step * 15)
		checkDrawn(rotation)
		assertEq(string.find(rotation, "-0.00", 1, true), nil, "minus zero at step " .. step)
	end
	checkDrawn(GameScreens.QUESTION)
	checkDrawn(GameScreens.REWARD)
	for _, answer in GameScreens.ANSWERS do
		checkDrawn(answer)
	end
end)

-- Shows a and then b in one slot. Both wait for their font, and get it in the given order.
local function showTwo(order: { number }, beforeFonts: ((slot: formulaSlot.FormulaSlot) -> ())?): { Instance }
	local stage = Instance.new("Frame")
	local slot = formulaSlot(stage, {
		measureText = function(text, _font, size)
			coroutine.yield()
			return { width = #text * size / 2, height = size }
		end,
	})
	local waiting: { thread } = {}
	for i, tex in { "a", "b" } do
		waiting[i] = coroutine.create(function()
			slot.show(tex)
		end)
		coroutine.resume(waiting[i])
	end
	if beforeFonts then
		beforeFonts(slot)
	end
	for _, i in order do
		local ok, problem = coroutine.resume(waiting[i])
		assertEq(problem, nil, "error")
		assertEq(ok and coroutine.status(waiting[i]), "dead", "drawn")
	end
	return stage:GetChildren()
end

runTest("formula slot: the newest formula stays, whichever gets its font first", function()
	for _, order in { { 1, 2 }, { 2, 1 } } do
		local shown = showTwo(order)
		assertEq(#shown, 1, "formulas on screen")
		assertEq((shown[1] :: TextLabel).Text, "b", "the one that stays")
	end
end)

runTest("formula slot: a formula that is still waiting when the slot is cleared never shows", function()
	local shown = showTwo({ 1, 2 }, function(slot)
		slot.clear()
	end)
	assertEq(#shown, 0, "formulas on screen")
end)

print(string.format("Examples.spec: %d passed, %d failed", passed, failed))
for _, msg in ipairs(failures) do
	warn(msg)
end

return {
	passed = passed,
	failed = failed,
	failures = failures,
}
