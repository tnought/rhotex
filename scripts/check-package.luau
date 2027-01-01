--!strict
-- Checks what a registry install would get: the manifest, the files Wally packs, and the shape of the built model.
-- Usage, from the project folder:
--   rojo build default.project.json --output build/RhoTeX.rbxm
--   wally manifest-to-json > build/package-manifest.json
--   wally package --list > build/package-files.txt
--   lune run scripts/check-package

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox") :: any
local serde = require("@lune/serde")

-- Everything a published version holds, in the order of table.sort. Wally can't take a version back, so a new file
-- is added here on purpose.
local PACKED = {
	"LICENSE",
	"README.md",
	"default.project.json",
	"src",
	"src/MathLayout.luau",
	"src/MathParser.luau",
	"src/MathRenderer.luau",
	"src/MathShapes.luau",
	"src/MathSigns.luau",
	"src/init.luau",
	"wally.toml",
}
local MODULES = { "MathLayout", "MathParser", "MathRenderer", "MathShapes", "MathSigns" }
-- Who the package is and where it installs. A registry keeps a published name and version for good.
local MANIFEST = {
	{ "name", "tnought/rhotex" },
	{ "realm", "shared" },
	{ "license", "MIT" },
	{ "registry", "https://github.com/UpliftGames/wally-index" },
	{ "private", false },
}

local problems: { string } = {}

local function sameList(found: { string }, wanted: { string }): boolean
	if #found ~= #wanted then
		return false
	end
	for index, name in wanted do
		if found[index] ~= name then
			return false
		end
	end
	return true
end

-- The manifest as Wally reads it.
local decoded = serde.decode("json", fs.readFile("build/package-manifest.json"))
local manifest = decoded.package
for _, field in MANIFEST do
	local key, wanted = field[1], field[2]
	if manifest[key] ~= wanted then
		table.insert(problems, `wally.toml: {key} is {tostring(manifest[key])}, expected {tostring(wanted)}`)
	end
end
local version = tostring(manifest.version)
if not string.match(version, "^%d+%.%d+%.%d+$") then
	table.insert(problems, `wally.toml: version is {version}, expected three numbers such as 0.1.0`)
end
-- RhoTeX needs no other package. One named here would install in every game that uses RhoTeX, so it is added on purpose.
for _, key in { "dependencies", "server-dependencies", "dev-dependencies" } do
	local names: { string } = {}
	for name in decoded[key] or {} do
		table.insert(names, name)
	end
	if #names > 0 then
		table.sort(names)
		table.insert(problems, `wally.toml: [{key}] names {table.concat(names, ", ")}, expected none`)
	end
end

-- Wally lists the files in the order it found them, as ./src/init.luau or with the whole path of the folder.
local root = string.gsub(process.cwd, "\\", "/")
local packed: { string } = {}
for line in string.gmatch(fs.readFile("build/package-files.txt"), "[^\r\n]+") do
	local path = string.gsub(line, "\\", "/")
	if string.sub(path, 1, #root) == root then
		path = string.sub(path, #root + 1)
	end
	table.insert(packed, (string.gsub(path, "^%./", "")))
end
table.sort(packed)
if not sameList(packed, PACKED) then
	table.insert(problems, "Wally would pack: " .. table.concat(packed, ", "))
	table.insert(problems, "         expected: " .. table.concat(PACKED, ", "))
end

-- A place instead of a module is what Rojo makes of a project file with a DataModel in it.
local roots = roblox.deserializeModel(fs.readFile("build/RhoTeX.rbxm"))
local rootNames: { string } = {}
for _, instance in roots do
	table.insert(rootNames, `{instance.ClassName} {instance.Name}`)
end
if not sameList(rootNames, { "ModuleScript RhoTeX" }) then
	table.insert(
		problems,
		"The model holds: " .. table.concat(rootNames, ", ") .. "; expected one ModuleScript RhoTeX"
	)
else
	local children: { string } = {}
	for _, child in roots[1]:GetDescendants() do
		table.insert(children, `{child.ClassName} {child.Name}`)
	end
	table.sort(children)
	local wanted: { string } = {}
	for _, name in MODULES do
		table.insert(wanted, "ModuleScript " .. name)
	end
	if not sameList(children, wanted) then
		table.insert(problems, "RhoTeX holds: " .. table.concat(children, ", "))
	end
end

if #problems > 0 then
	print(table.concat(problems, "\n"))
	process.exit(1)
end
print(`Package {manifest.name} {version}: {#PACKED} files, and a ModuleScript RhoTeX with {#MODULES} modules`)
