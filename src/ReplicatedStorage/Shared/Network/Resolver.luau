--!strict
-- Flattens Packets into sorted dotted paths, and names the nearest real paths when
-- asked for one that does not exist. Ported from AB Testing Place.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Path = require(Shared.Utility.Path)
local Tree = require(script.Parent.Packets)

local MAX_SUGGESTIONS = 12

local Resolver = {}

Resolver.Definitions = {} :: { [string]: any }
Resolver.Paths = {} :: { string }

local branches: { [string]: { [string]: boolean } } = {}

Path.Explore(Tree, nil, function(node: any): boolean
	local value = node.Value

	if type(value) == "table" and value.__Packet then
		Resolver.Definitions[node.PathString] = value
		table.insert(Resolver.Paths, node.PathString)
		return true
	end

	return false
end, { IncludeInstanceChildren = false })

table.sort(Resolver.Paths)

-- Every prefix maps to its immediate child segments, so an unknown path can report
-- its nearest real neighbours without scanning the whole set.
for _, pathString in Resolver.Paths do
	local segments = Path.Normalize(pathString)

	for index = 1, #segments do
		local prefix = Path.ToString(table.move(segments, 1, index - 1, 1, {}))
		local bucket = branches[prefix]

		if not bucket then
			bucket = {}
			branches[prefix] = bucket
		end

		bucket[tostring(segments[index])] = true
	end
end

function Resolver.Describe(_self: any, pathValue: any): string
	local segments = Path.Normalize(pathValue)

	for index = #segments, 1, -1 do
		local prefix = Path.ToString(table.move(segments, 1, index - 1, 1, {}))
		local bucket = branches[prefix]

		if not bucket then
			continue
		end

		local names = {}

		for name in bucket do
			table.insert(names, if prefix == "" then name else prefix .. "." .. name)
		end

		table.sort(names)

		local shown = table.move(names, 1, math.min(#names, MAX_SUGGESTIONS), 1, {})
		local more = if #names > #shown then (" (+%d more)"):format(#names - #shown) else ""

		if prefix == "" then
			return ("There are %d root paths: %s%s"):format(#names, table.concat(shown, ", "), more)
		end

		return ("There are %d paths under %q: %s%s"):format(#names, prefix, table.concat(shown, ", "), more)
	end

	return ("There are %d known paths: %s"):format(#Resolver.Paths, table.concat(Resolver.Paths, ", "))
end

function Resolver.Assert(self: any, pathValue: any): string
	local key = Path.ToString(pathValue)

	if not Resolver.Definitions[key] then
		error(("[DanceDanceStep] Unknown packet path %q. %s"):format(key, self:Describe(key)), 3)
	end

	return key
end

function Resolver.AssertDirection(self: any, pathValue: any, direction: string): string
	local key = self:Assert(pathValue)

	if not Resolver.Definitions[key].Direction[direction] then
		error(("[DanceDanceStep] %q is not declared %s. %s"):format(key, direction, self:Describe(key)), 3)
	end

	return key
end

return Resolver
