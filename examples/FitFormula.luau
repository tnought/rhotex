--!strict
-- Puts a formula in the middle of the frame it's in, and shrinks it while that frame is too small, as on a phone.

local RhoTeX = require("../src")

-- How much the UIScales in `object` and around it enlarge everything inside it.
local function scaleIn(object: Instance?): number
	if not object then
		return 1
	end
	local own = object:FindFirstChildWhichIsA("UIScale")
	return (if own then own.Scale else 1) * scaleIn(object.Parent)
end

local function fitFormula(view: RhoTeX.View)
	local root, box = view.root, view.box
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.Position = UDim2.fromScale(0.5, 0.5)

	local scale = Instance.new("UIScale")
	scale.Parent = root

	-- Asks the formula for its frame each time. Roblox keeps this function as long as the frame lives, so if it held the
	-- frame itself, a frame that nobody destroys would stay in memory.
	local function fit()
		local stage = root.Parent
		if stage and stage:IsA("GuiObject") then
			-- AbsoluteSize is the size on screen, and the formula's own size is the one before any UIScale.
			local room = stage.AbsoluteSize / scaleIn(stage)
			scale.Scale = math.min(1, room.X / box.width, room.Y / (box.ascent + box.descent))
		end
	end
	local connection = (root.Parent :: GuiObject):GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	root.Destroying:Once(function()
		connection:Disconnect()
	end)
	fit()
end

return fitFormula
