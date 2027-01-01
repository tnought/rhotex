--!strict
-- ReplicatedStorage/RhoTeX/MathSigns.luau
-- Which font draws each sign, how large and where. No font in Roblox has all of LaTeX's signs in LaTeX's shapes, so each
-- one comes from the font that draws it most like LaTeX. Layout turns these numbers into labels.

local MathParser = require("./MathParser")

-- `weight` and `style` are names of Roblox's enums, so that this file also loads outside of Roblox.
export type Face = { family: string, weight: string?, style: string? }

-- One character of a sign. Fonts leave different room around each character, so `inkX` and `inkY` say where the middle of
-- its ink is: from the left and the top of a label of size 1. The other numbers are shares of the text size.
export type Mark = {
	face: Face,
	text: string, -- not always the sign itself, because some fonts have its shape under another character
	size: number, -- of the label
	inkX: number,
	inkY: number,
	x: number, -- where the middle of the ink goes: this far to the right of the middle of the sign, …
	y: number, -- … and this far above the middle of the line, or above the line itself if the sign stands on it
}

-- "level" signs are level with fraction bars. "standing" ones stand on the line, and so do "letter" ones, which are as
-- heavy as letters. The others are made of lines as thin as fraction bars, and get thicker with them.
export type Kind = "level" | "standing" | "letter"

export type Sign = {
	marks: { Mark },
	width: number, -- with the room that LaTeX leaves around it
	kind: Kind,
}

-- Sums, integrals and so on. `width` and `height` are those of the ink.
export type Operator = {
	marks: { Mark },
	width: number,
	height: number,
	small: number, -- its size inside a fraction or a line of text, as a share of the one it has on its own
	lean: number, -- how far its top is to the right of its bottom
	limits: MathParser.Limits,
}

-- Merriweather Light and Guru also draw the letters and digits. A player's device downloads the fonts that don't come
-- with Roblox once, when a formula first needs them. Most take less than half a megabyte, but IBM Plex takes 2.4 MB,
-- M PLUS 3.3 MB and Noto Serif 5.8 MB.
local MERRIWEATHER = "rbxasset://fonts/families/Merriweather.json"
local GURU = "rbxasset://fonts/families/Guru.json"
local SOURCE_SANS = "rbxasset://fonts/families/SourceSansPro.json"
local PLAYFAIR = "rbxassetid://12187374765" -- Playfair Display
local QUICKSAND = "rbxassetid://12187371324"
local ITALIANNO = "rbxassetid://12187374273"
local INTER = "rbxassetid://12187365364"
local FIRA_SANS = "rbxassetid://12187374954"
local IBM_PLEX = "rbxassetid://12187364147" -- IBM Plex Sans JP
local M_PLUS = "rbxassetid://12188570269" -- M PLUS Rounded 1c
local NOTO_SERIF = "rbxassetid://12187368093" -- Noto Serif TC

-- Signs that a font has in the right shape, but as another character.
local DRAWN_AS: { [string]: string } = {
	["∘"] = "°",
	["∖"] = "\\",
	["∼"] = "~",
	["∣"] = "|",
	["∥"] = "‖",
	["⋯"] = "…",
	["∗"] = "*",
}

local signs: { [string]: Sign } = {}

-- Each row has the size, the middle of the ink from the left and from the top, the width, and how far up the ink goes.
local function add(face: Face, kind: Kind, rows: { [string]: { number } })
	for sign, row in rows do
		local size, inkX, inkY, width, y = table.unpack(row)
		local text = DRAWN_AS[sign] or sign
		local mark = { face = face, text = text, size = size, inkX = inkX, inkY = inkY, x = 0, y = y or 0 }
		signs[sign] = { marks = { mark }, width = width, kind = kind }
	end
end

-- The signs of arithmetic, as thin as LaTeX's.
add({ family = PLAYFAIR }, "level", {
	["+"] = { 1.53, 0.22, 0.545, 0.67 },
	["−"] = { 1.41, 0.243, 0.545, 0.67 },
	["="] = { 1.54, 0.243, 0.545, 0.67 },
	["<"] = { 1.43, 0.212, 0.545, 0.67 },
	[">"] = { 1.43, 0.244, 0.545, 0.67 },
	["÷"] = { 1.58, 0.243, 0.546, 0.67 },
	["·"] = { 1.1, 0.099, 0.611, 0.24 },
	["•"] = { 1.57, 0.165, 0.61, 0.43 },
	["≤"] = { 1.46, 0.225, 0.593, 0.67 },
	["≥"] = { 1.46, 0.24, 0.593, 0.67 },
	["≠"] = { 1.54, 0.24, 0.545, 0.67 },
})
add({ family = SOURCE_SANS, weight = "Light" }, "level", {
	["×"] = { 1.37, 0.191, 0.52, 0.67 },
	["∘"] = { 1.82, 0.124, 0.333, 0.43 },
	["∖"] = { 1.25, 0.141, 0.564, 0.43 },
	["∼"] = { 1.84, 0.19, 0.52, 0.67 },
	["∣"] = { 1.09, 0.09, 0.584, 0.24 },
	["⋯"] = { 1.45, 0.385, 0.756, 1.01 },
})
add({ family = SOURCE_SANS, weight = "Light" }, "standing", {
	["…"] = { 1.45, 0.385, 0.756, 1.01, 0.053 },
})
add({ family = QUICKSAND, weight = "SemiBold" }, "level", {
	["∗"] = { 1.45, 0.139, 0.364, 0.43 },
})
signs["*"] = signs["∗"]
add({ family = INTER, weight = "ExtraLight" }, "level", {
	["≈"] = { 1.48, 0.266, 0.565, 0.67, 0.016 },
})

-- Relations, sets and logic, with round ends. Only these two need a sharp tip.
add({ family = IBM_PLEX, weight = "Light" }, "level", {
	["∧"] = { 1.16, 0.333, 0.455, 0.58, 0.033 },
	["∨"] = { 1.16, 0.333, 0.452, 0.58, 0.033 },
})
add({ family = M_PLUS, weight = "Light" }, "level", {
	["≡"] = { 1.49, 0.253, 0.529, 0.67 },
	["≃"] = { 1.59, 0.256, 0.518, 0.67 },
	["≅"] = { 1.53, 0.253, 0.511, 0.67, 0.048 },
	["∝"] = { 1.38, 0.241, 0.549, 0.67, -0.03 },
	["∥"] = { 1.25, 0.17, 0.525, 0.43 },
	["⊥"] = { 1.18, 0.298, 0.478, 0.67, 0.073 },
	["∈"] = { 1.42, 0.196, 0.549, 0.58 },
	["∉"] = { 1.42, 0.196, 0.549, 0.58 },
	["∋"] = { 1.42, 0.216, 0.549, 0.58 },
	["⊂"] = { 1.44, 0.223, 0.549, 0.67 },
	["⊃"] = { 1.44, 0.243, 0.549, 0.67 },
	["⊆"] = { 1.43, 0.257, 0.527, 0.67 },
	["⊇"] = { 1.43, 0.257, 0.527, 0.67 },
	["∪"] = { 1.41, 0.216, 0.542, 0.58, 0.033 },
	["∩"] = { 1.41, 0.216, 0.529, 0.58, 0.033 },
	["¬"] = { 1.41, 0.209, 0.529, 0.58, -0.024 },
})
add({ family = M_PLUS, weight = "Light" }, "standing", {
	["∀"] = { 1.24, 0.223, 0.478, 0.48, 0.291 },
	["∃"] = { 1.26, 0.192, 0.478, 0.48, 0.3 },
	["∅"] = { 1.28, 0.211, 0.478, 0.43, 0.3 },
})

-- Arrows with curved heads, and capitals with serifs that are as heavy as the letters.
add({ family = NOTO_SERIF }, "level", {
	["∴"] = { 1.14, 0.348, 0.546, 0.58, -0.048 },
	["∵"] = { 1.14, 0.348, 0.544, 0.58, -0.048 },
	["→"] = { 1.23, 0.35, 0.537, 0.87 },
	["←"] = { 1.23, 0.346, 0.537, 0.87 },
	["↔"] = { 1.23, 0.348, 0.537, 0.87 },
	["↑"] = { 1.2, 0.348, 0.535, 0.43 },
	["↓"] = { 1.2, 0.348, 0.538, 0.43 },
	["⇒"] = { 1.14, 0.355, 0.545, 0.87 },
	["⇐"] = { 1.14, 0.341, 0.545, 0.87 },
	["⇔"] = { 1.17, 0.348, 0.545, 0.87 },
})
add({ family = NOTO_SERIF }, "standing", {
	["∠"] = { 1.08, 0.344, 0.542, 0.62, 0.3 },
	["△"] = { 1.05, 0.348, 0.509, 0.77, 0.31 },
})
add({ family = NOTO_SERIF }, "letter", {
	["∇"] = { 1.3, 0.347, 0.542, 0.72, 0.281 },
	["ℏ"] = { 1.11, 0.356, 0.523, 0.47, 0.296 },
	["Γ"] = { 1.17, 0.217, 0.547, 0.48, 0.296 },
	["Θ"] = { 1.17, 0.267, 0.547, 0.63, 0.296 },
	["Λ"] = { 1.17, 0.247, 0.545, 0.63, 0.296 },
	["Ξ"] = { 1.17, 0.222, 0.547, 0.52, 0.296 },
	["Π"] = { 1.17, 0.293, 0.547, 0.64, 0.296 },
	["Σ"] = { 1.17, 0.203, 0.547, 0.53, 0.296 },
	["Φ"] = { 1.17, 0.268, 0.546, 0.65, 0.296 },
	["Ψ"] = { 1.17, 0.286, 0.547, 0.76, 0.296 },
})

-- Signs that look like letters.
add({ family = SOURCE_SANS, style = "Italic" }, "letter", {
	["∂"] = { 1.19, 0.206, 0.522, 0.51, 0.3 },
	["ℓ"] = { 1.06, 0.176, 0.501, 0.36, 0.296 },
})
add({ family = MERRIWEATHER, weight = "Light" }, "letter", {
	["Δ"] = { 1, 0.344, 0.488, 0.65, 0.296 },
	["Ω"] = { 1, 0.376, 0.484, 0.73, 0.296 },
})
add({ family = MERRIWEATHER, weight = "Light", style = "Italic" }, "letter", {
	["∞"] = { 1.27, 0.373, 0.543, 0.87, 0.187 },
})

local function at(mark: Mark, x: number, y: number): Mark
	local moved = table.clone(mark)
	moved.x, moved.y = x, y
	return moved
end

-- In LaTeX the plus stands on the minus. Fonts leave a gap between them.
local plus, minus = signs["+"].marks[1], table.clone(signs["−"].marks[1])
minus.size = plus.size -- where the two are equally wide
signs["±"] = { marks = { at(plus, 0, 0.071), at(minus, 0, -0.199) }, width = 0.67, kind = "level" }
signs["∓"] = { marks = { at(plus, 0, -0.071), at(minus, 0, 0.199) }, width = 0.67, kind = "level" }

-- Twice the single sign, so that they have the same angle and line.
local less, greater = signs["<"].marks[1], signs[">"].marks[1]
signs["≪"] = { marks = { at(less, -0.13, 0), at(less, 0.13, 0) }, width = 0.87, kind = "level" }
signs["≫"] = { marks = { at(greater, -0.13, 0), at(greater, 0.13, 0) }, width = 0.87, kind = "level" }

local function tall(
	face: Face,
	text: string,
	size: number,
	inkX: number,
	inkY: number,
	width: number
): Operator
	return {
		marks = { { face = face, text = text, size = size, inkX = inkX, inkY = inkY, x = 0, y = 0 } },
		width = width,
		height = 1.212,
		small = 1 / 1.4,
		lean = 0,
		limits = "auto",
	}
end

local INTEGRAL: Mark = {
	face = { family = SOURCE_SANS, weight = "Light", style = "Italic" },
	text = "∫",
	size = 2.555,
	inkX = 0.138,
	inkY = 0.532,
	x = 0,
	y = 0,
}
local RING: Mark =
	{ face = { family = GURU }, text = "○", size = 0.876, inkX = 0.303, inkY = 0.506, x = 0, y = 0 }
local INTEGRAL_STEP = 0.45 -- between the signs of a double or triple integral

local function integral(count: number, ring: Mark?): Operator
	local marks: { Mark } = {}
	for i = 1, count do
		marks[i] = at(INTEGRAL, (i - (count + 1) / 2) * INTEGRAL_STEP, 0)
	end
	if ring ~= nil then
		table.insert(marks, ring)
	end
	return {
		marks = marks,
		width = 0.8 + (count - 1) * INTEGRAL_STEP,
		height = 1.923,
		small = 0.5,
		lean = 0.384,
		limits = "never",
	}
end

local operators: { [string]: Operator } = {
	["∑"] = tall({ family = ITALIANNO }, "∑", 2.503, 0.216, 0.398, 1.039),
	["∏"] = tall({ family = PLAYFAIR, weight = "Medium" }, "∏", 1.817, 0.286, 0.614, 0.939),
	["⋃"] = tall({ family = M_PLUS, weight = "Light" }, "⋃", 1.874, 0.27, 0.556, 0.803),
	["⋂"] = tall({ family = M_PLUS, weight = "Light" }, "⋂", 1.874, 0.266, 0.549, 0.801),
	["∫"] = integral(1),
	["∬"] = integral(2),
	["∭"] = integral(3),
	["∮"] = integral(1, RING),
}

-- Lower-case Greek letters are as tall as Merriweather's in this one, so they are plain text.
local greek: Face = { family = FIRA_SANS, weight = "Light", style = "Italic" }

return {
	MERRIWEATHER = MERRIWEATHER,
	GURU = GURU,
	greek = greek,
	signs = signs,
	operators = operators,
}
