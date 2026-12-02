--!strict
-- The profile's own reads and writes, merged onto ProfileObject so they resolve as
-- object:Set(...) rather than through .Methods. Every other module in this folder writes
-- through these.
--
-- The saved table is flat. Its public half is a second table holding the same values (the same
-- nested tables, and each top-level value copied across on every write), and that half is the
-- replica's data: one Set saves and replicates. Private roots (Template.Private) are only ever in
-- the saved table and go through SetPrivate/GetPrivate.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Path = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Utility"):WaitForChild("Path"))
local Template = require(script.Parent.Parent.Template)

local __index__ = {}

local nextListenerId = 0

-- Wildcard patterns are bucketed by their first segment, so a write under stats never tests a
-- pattern rooted at cosmetics. A pattern that starts with a wildcard can match any root.
local ANY_ROOT = "\0"

local function allocateId(): string
	nextListenerId += 1

	return tostring(nextListenerId)
end

local function rootOf(segments: { any }): string
	local first = tostring(segments[1])

	return if first == "*" or first == "**" then ANY_ROOT else first
end

local function scan(bucket: any, segments: { any }, key: string, new: any, old: any)
	if bucket == nil then
		return
	end

	for _, entry in bucket do
		if Path.MatchSegments(entry.segments, segments) then
			task.spawn(entry.callback, new, old, segments, key)
		end
	end
end

local function notify(self: any, segments: { any }, key: string, new: any, old: any)
	local bucket = self._Listeners.Exact[key]

	if bucket ~= nil then
		for _, entry in bucket do
			task.spawn(entry.callback, new, old, segments, key)
		end
	end

	local wildcard = self._Listeners.Wildcard

	scan(wildcard[tostring(segments[1])], segments, key, new, old)
	scan(wildcard[ANY_ROOT], segments, key, new, old)
end

-- Writing a table announces every leaf beneath it, or a listener on stats.bestScore would stay
-- silent when stats is replaced whole.
local function notifyTree(self: any, segments: { any }, new: any, old: any, key: string?)
	if new == old then
		return
	end

	local here = key or Path.ToString(segments)

	if #segments > 0 then
		notify(self, segments, here, new, old)
	end

	local newIsTable = type(new) == "table"
	local oldIsTable = type(old) == "table"

	if not newIsTable and not oldIsTable then
		return
	end

	local keys = {}

	if oldIsTable then
		for child in old do
			keys[child] = true
		end
	end

	if newIsTable then
		for child in new do
			keys[child] = true
		end
	end

	for child in keys do
		local childSegments = table.clone(segments)
		table.insert(childSegments, child)

		notifyTree(
			self,
			childSegments,
			if newIsTable then new[child] else nil,
			if oldIsTable then old[child] else nil,
			if #segments > 0 then `{here}.{child}` else tostring(child)
		)
	end
end

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end

	local copy = {}

	for key, child in value do
		copy[key] = deepCopy(child)
	end

	return copy
end

local function deepEqual(a: any, b: any): boolean
	if a == b then
		return true
	end

	if type(a) ~= "table" or type(b) ~= "table" then
		return false
	end

	for key, value in a do
		if not deepEqual(value, b[key]) then
			return false
		end
	end

	for key in b do
		if a[key] == nil then
			return false
		end
	end

	return true
end

local function publicSegments(target: Path.PathValue, method: string): { any }
	local segments = Path.Normalize(target)

	assert(#segments > 0, `ProfileObject:{method} cannot write the root path`)

	if Template.Private[segments[1]] then
		error(`[DanceDanceStep] {segments[1]} is private; use SetPrivate`, 3)
	end

	return segments
end

-- Replica:Set walks to the second-to-last segment and expects it to exist, so every missing
-- level is created as its own write first.
local function ensurePublicContainers(self: any, segments: { any })
	local prefix = {}

	for index = 1, #segments - 1 do
		table.insert(prefix, segments[index])

		local current = Path.GetRaw(self.Public, prefix)

		if current == nil then
			self.Replica:Set(table.clone(prefix), {})
		elseif type(current) ~= "table" then
			error(`[DanceDanceStep] {Path.ToString(prefix)} is a {typeof(current)} and cannot hold children`, 4)
		end
	end
end

local function ensureRawContainers(root: any, segments: { any })
	local node = root

	for index = 1, #segments - 1 do
		local key = segments[index]
		local nextNode = node[key]

		if nextNode == nil then
			nextNode = {}
			node[key] = nextNode
		elseif type(nextNode) ~= "table" then
			error(`[DanceDanceStep] {tostring(key)} is a {typeof(nextNode)} and cannot hold children`, 4)
		end

		node = nextNode
	end
end

-- The replica only ever writes the public half; a top-level value is carried across to the
-- saved table, and anything deeper is already shared.
local function carryRoot(self: any, segments: { any })
	local root = segments[1]

	self.Data[root] = self.Public[root]
end

local function inactive(self: any, what: string, segments: { any }): boolean
	if self:IsActive() then
		return false
	end

	warn(`[DanceDanceStep] {self.Player.Name}: {what} {Path.ToString(segments)} on an inactive profile`)

	return true
end

function __index__.Set(self: any, target: Path.PathValue, value: any): boolean
	local segments = publicSegments(target, "Set")

	if inactive(self, "write to", segments) then
		return false
	end

	local old = Path.GetRaw(self.Public, segments)

	if old == value then
		return true
	end

	ensurePublicContainers(self, segments)
	self.Replica:Set(segments, value)
	carryRoot(self, segments)
	notifyTree(self, segments, value, old)
	self:_Changed()

	return true
end

-- Many leaves under one parent as one replica message. Listeners hear each leaf as a Set.
function __index__.SetValues(self: any, target: Path.PathValue, values: { [any]: any }): boolean
	local segments = publicSegments(target, "SetValues")

	if next(values) == nil then
		return true
	end

	if inactive(self, "batch write to", segments) then
		return false
	end

	local parent = Path.GetRaw(self.Public, segments)
	local olds = {}

	for key in values do
		olds[key] = if type(parent) == "table" then parent[key] else nil
	end

	-- Replica:SetValues writes onto an existing parent, so the chain up to and including it must
	-- stand: hence the dummy leaf pushing the ensure one level deeper than Set needs.
	ensurePublicContainers(self, Path.Push(segments, "_"))
	self.Replica:SetValues(segments, values)
	carryRoot(self, segments)

	for key, value in values do
		notifyTree(self, Path.Push(segments, key), value, olds[key])
	end

	self:_Changed()

	return true
end

-- Many keys under one parent removed as one replica message (PlayerDataWrites.RemoveKeys).
-- Keys not held are skipped.
function __index__.RemoveValues(self: any, target: Path.PathValue, keys: { any }): boolean
	local segments = publicSegments(target, "RemoveValues")

	if inactive(self, "batch removal under", segments) then
		return false
	end

	local parent = Path.GetRaw(self.Public, segments)

	if type(parent) ~= "table" then
		return true
	end

	local present, olds = {}, {}

	for _, key in keys do
		if parent[key] ~= nil and olds[key] == nil then
			olds[key] = parent[key]
			table.insert(present, key)
		end
	end

	if #present == 0 then
		return true
	end

	self.Replica:Write("RemoveKeys", segments, present)

	local here = Path.ToString(segments)

	for _, key in present do
		notifyTree(self, Path.Push(segments, key), nil, olds[key], `{here}.{key}`)
	end

	self:_Changed()

	return true
end

-- A copy of the value at the path, handed to mutate to change in place or replace by returning
-- one, and written back only when it came out different: a record normalised on every read
-- writes nothing when nothing moved. Returns the value now held, which is read-only.
function __index__.Update(self: any, target: Path.PathValue, mutate: (any) -> any?): any
	local segments = publicSegments(target, "Update")
	local current = Path.GetRaw(self.Public, segments)
	local copy = deepCopy(current)
	local result = mutate(copy)

	if result == nil then
		result = copy
	end

	if deepEqual(result, current) then
		return current
	end

	self:Set(segments, result)

	return result
end

function __index__.Get(self: any, target: Path.PathValue?): any
	if target == nil then
		return self.Public
	end

	return Path.GetRaw(self.Public, target)
end

-- Patterns are allowed: "stats.**" matches every descendant, "cosmetics.*" one level.
-- Callback(new, old, segments, key).
function __index__.OnSet(self: any, target: Path.PathValue, callback: (...any) -> ()): any
	assert(type(callback) == "function", "ProfileObject:OnSet expected a function")

	local segments = Path.Normalize(target)

	assert(#segments > 0, "ProfileObject:OnSet cannot listen to the root path")

	local id = allocateId()
	local entry = { segments = segments, callback = callback }
	local store

	if Path.HasWildcards(segments) then
		local root = rootOf(segments)

		store = self._Listeners.Wildcard[root] or {}
		self._Listeners.Wildcard[root] = store
	else
		local key = Path.ToString(segments)

		store = self._Listeners.Exact[key] or {}
		self._Listeners.Exact[key] = store
	end

	store[id] = entry

	local connection = { Connected = true }

	function connection.Disconnect(this: any)
		if this.Connected then
			this.Connected = false
			store[id] = nil
		end
	end

	return connection
end

-- Saved, never handed to the replica.
function __index__.SetPrivate(self: any, target: Path.PathValue, value: any): boolean
	local segments = Path.Normalize(target)

	assert(#segments > 0, "ProfileObject:SetPrivate cannot write the root path")

	if not Template.Private[segments[1]] then
		error(`[DanceDanceStep] {segments[1]} is public; use Set`, 2)
	end

	if inactive(self, "private write to", segments) then
		return false
	end

	ensureRawContainers(self.Data, segments)
	Path.Set(self.Data, segments, value)
	self.Dirty = true

	return true
end

function __index__.GetPrivate(self: any, target: Path.PathValue): any
	local segments = Path.Normalize(target)

	assert(Template.Private[segments[1]], "ProfileObject:GetPrivate reads a private root")

	return Path.GetRaw(self.Data, segments)
end

return __index__
