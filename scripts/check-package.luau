--!strict
-- Checks what a registry install would get: the two manifests, the files Wally and pesde pack, and the shape of the
-- built model. Also that the pages and the changelog name the version of the manifests.
-- Usage, from the project folder:
--   rojo build default.project.json --output build/RhoTeX.rbxm
--   wally manifest-to-json > build/package-manifest.json
--   wally package --list > build/package-files.txt
--   lune run scripts/pesde-package $(git rev-parse HEAD)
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
-- Whoever copies 0.1.0 from a page gets the newest 0.1.x, so a page only has to change for a 0.2.0. It can't name a patch
-- that is newer than the package.
local function canInstall(named: string): boolean
	local line, patch = string.match(version, "^(%d+%.%d+%.)(%d+)$")
	local namedLine, namedPatch = string.match(named, "^(%d+%.%d+%.)(%d+)")
	return patch ~= nil
		and namedLine == line
		and (tonumber(namedPatch) :: number) <= (tonumber(patch) :: number)
end
for _, page in { "README.md", "docs/getting-started.md" } do
	local count = 0
	for named in string.gmatch(fs.readFile(page), "tnought/rhotex@([%d%.]+)") do
		count += 1
		if not canInstall(named) then
			table.insert(problems, `{page}: installs {named}, but wally.toml has version {version}`)
		end
	end
	if count == 0 then
		table.insert(problems, `{page}: doesn't say how to install tnought/rhotex@{version}`)
	end
end
local hasNotes = false
for heading in string.gmatch("\n" .. fs.readFile("CHANGELOG.md"), "\n## (%S+)") do
	hasNotes = hasNotes or heading == version
end
if not hasNotes then
	table.insert(problems, `CHANGELOG.md: has no heading for {version}, the version in wally.toml`)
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

-- pesde publishes the same package: the same facts in its own manifest, and the same files but Wally's and Rojo's.
local pesde = serde.decode("toml", fs.readFile("build/pesde/pesde.toml"))
local wally = serde.decode("toml", fs.readFile("wally.toml")).package
for _, key in { "name", "version", "description", "license", "repository" } do
	if pesde[key] == nil or pesde[key] ~= wally[key] then
		table.insert(
			problems,
			`pesde.toml: {key} is {tostring(pesde[key])}, wally.toml has {tostring(wally[key])}`
		)
	end
end
if not sameList(pesde.authors or {}, wally.authors or {}) then
	table.insert(problems, "pesde.toml: authors aren't the ones in wally.toml")
end
if pesde.private then
	table.insert(problems, "pesde.toml: is private")
end
if (pesde.indices or {}).default ~= "https://github.com/pesde-pkg/index" then
	table.insert(problems, "pesde.toml: the default index isn't pesde's own")
end
local target = pesde.target or {}
if
	target.environment ~= "roblox"
	or target.lib ~= "src/init.luau"
	or not sameList(target.build_files or {}, { "src" })
then
	table.insert(problems, "pesde.toml: [target] isn't roblox with src/init.luau and the folder src")
end
for _, key in { "dependencies", "peer_dependencies", "dev_dependencies" } do
	if pesde[key] ~= nil then
		table.insert(problems, `pesde.toml: has [{key}], expected none`)
	end
end
if not sameList(pesde.includes or {}, { "pesde.toml", "README.md", "LICENSE", "src/**/*.luau" }) then
	table.insert(problems, "pesde.toml: includes other files than expected")
end
local copied: { string } = {}
for _, name in fs.readDir("build/pesde/src") do
	table.insert(copied, "src/" .. name)
end
table.sort(copied)
local sources: { string } = {}
for _, name in PACKED do
	if string.sub(name, 1, 4) == "src/" then
		table.insert(sources, name)
	end
end
if not sameList(copied, sources) then
	table.insert(problems, "pesde would pack: " .. table.concat(copied, ", "))
end
local page = fs.readFile("build/pesde/README.md")
local function checkLink(link: string)
	if
		not string.match(link, "^https://")
		and not string.match(link, "^mailto:")
		and string.sub(link, 1, 1) ~= "#"
	then
		table.insert(problems, `build/pesde/README.md: {link} leads nowhere on pesde's site`)
	end
end
-- Every form a link can have, also the ones that scripts/pesde-package.luau doesn't rewrite.
for _, pattern in { "%]%(%s*<?([^)%s>]*)", "\n%s*%[[^%]\n]+%]:%s*<?([^%s>]+)" } do
	for link in string.gmatch(page, pattern) do
		checkLink(link)
	end
end
for _, attribute in { "src", "srcset", "href" } do
	for _, quote in { '"', "'" } do
		for link in string.gmatch(page, `%s{attribute}%s*=%s*{quote}([^{quote}]*){quote}`) do
			checkLink(link)
		end
	end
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
