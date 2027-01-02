--!strict
-- Puts what pesde publishes into build/pesde. It is a copy, because pesde shows the README on its own site, where links
-- to files of this repository lead nowhere: in the copy they point to GitHub, at the commit that is published.
-- Usage, from the project folder:
--   lune run scripts/pesde-package <commit>
-- Push that commit first, or the links stay dead. Then run `pesde install` and `pesde publish` in build/pesde.

local fs = require("@lune/fs")
local process = require("@lune/process")

local REPOSITORY = "https://github.com/tnought/rhotex"
local RAW = "https://raw.githubusercontent.com/tnought/rhotex"
local OUT = "build/pesde"

local commit = process.args[1]
if commit == nil or #commit ~= 40 or string.find(commit, "%X") then
	print("Name the whole commit: lune run scripts/pesde-package $(git rev-parse HEAD)")
	process.exit(1)
end

local function isPath(target: string): boolean
	return string.sub(target, 1, 1) ~= "#" and not string.match(target, "^%a[%w+.-]*:")
end

-- The README with every link to a file of the repository made absolute. Pictures need the raw file.
local function absolute(readme: string): string
	local result = string.gsub(
		readme,
		"(!?%[[^%[%]]*%]%()([^()%s]+)%)",
		function(before: string, target: string)
			if not isPath(target) then
				return nil
			end
			local base = REPOSITORY .. "/blob/"
			if string.sub(before, 1, 1) == "!" then
				base = RAW .. "/"
			elseif string.sub(target, -1) == "/" then
				base = REPOSITORY .. "/tree/"
			end
			return `{before}{base}{commit}/{target})`
		end
	)
	result = string.gsub(result, '(src%a*=")([^"]+)"', function(before: string, target: string)
		return if isPath(target) then `{before}{RAW}/{commit}/{target}"` else nil
	end)
	return result
end

if fs.isDir(OUT) then
	fs.removeDir(OUT)
end
fs.writeDir(OUT)
fs.copy("src", OUT .. "/src")
for _, name in { "LICENSE", "pesde.toml" } do
	fs.copy(name, OUT .. "/" .. name)
end
fs.writeFile(OUT .. "/README.md", absolute(fs.readFile("README.md")))
print(`{OUT} is ready, with links to {commit}`)
