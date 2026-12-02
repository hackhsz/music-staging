--!strict
-- The local profile's own reads, merged onto ProfileObject so they resolve as object:Get(...),
-- mirroring the server's so a path means the same thing on both sides. A local Set only predicts:
-- it changes this client's copy, and the server's next write on that path wins.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Path = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Utility"):WaitForChild("Path"))

local __index__ = {}

local nextListenerId = 0

-- Wildcard patterns are bucketed by their first segment; one that starts with a wildcard can
-- match any root.
local ANY_ROOT = "\0"

local function allocateId(): string
	nextListenerId += 1

	return tostring(nextListenerId)
end

local function rootOf(segments: { any }): string
	local first = tostring(segments[1])

	return if first == "*" or first == "**" then ANY_ROOT else first
end

-- A deferred listener is queued by its first matching write and called once before the next
-- frame renders, however many writes matched.
local function flush(self: any)
	local queue = self._DeferredQueue

	self._DeferredQueue = nil

	for _, entry in queue do
		entry.queued = false

		if entry.connected and not self.Destroyed then
			task.spawn(entry.callback)
		end
	end
end

local function fire(self: any, entry: any, new: any, old: any, segments: { any }, key: string)
	if not entry.deferred then
		task.spawn(entry.callback, new, old, segments, key)
		return
	end

	if entry.queued then
		return
	end

	entry.queued = true

	if self._DeferredQueue == nil then
		self._DeferredQueue = {}

		RunService.PreRender:Once(function()
			flush(self)
		end)
	end

	table.insert(self._DeferredQueue, entry)
end

local function scan(self: any, bucket: any, segments: { any }, key: string, new: any, old: any)
	if bucket == nil then
		return
	end

	for _, entry in bucket do
		if Path.MatchSegments(entry.segments, segments) then
			fire(self, entry, new, old, segments, key)
		end
	end
end

local function notify(self: any, segments: { any }, key: string, new: any, old: any)
	local bucket = self._Listeners.Exact[key]

	if bucket ~= nil then
		for _, entry in bucket do
			fire(self, entry, new, old, segments, key)
		end
	end

	local wildcard = self._Listeners.Wildcard

	scan(self, wildcard[tostring(segments[1])], segments, key, new, old)
	scan(self, wildcard[ANY_ROOT], segments, key, new, old)
end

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

-- The replica's changes are replayed through here, the same path a local Set takes.
__index__._NotifyTree = notifyTree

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

function __index__.Set(self: any, target: Path.PathValue, value: any): boolean
	local segments = Path.Normalize(target)

	assert(#segments > 0, "ProfileObject:Set cannot write the root path")

	if not self:IsActive() then
		return false
	end

	local old = Path.GetRaw(self.Public, segments)

	if old == value then
		return true
	end

	ensureRawContainers(self.Public, segments)
	Path.Set(self.Public, segments, value)
	notifyTree(self, segments, value, old)

	return true
end

function __index__.Get(self: any, target: Path.PathValue?): any
	if target == nil then
		return self.Public
	end

	return Path.GetRaw(self.Public, target)
end

local function listen(self: any, target: Path.PathValue, callback: (...any) -> (), deferred: boolean): any
	assert(type(callback) == "function", "ProfileObject:OnSet expected a function")

	local segments = Path.Normalize(target)

	assert(#segments > 0, "ProfileObject:OnSet cannot listen to the root path")

	local id = allocateId()
	local entry = { segments = segments, callback = callback, deferred = deferred, connected = true, queued = false }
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
			entry.connected = false
			store[id] = nil
		end
	end

	return connection
end

-- Patterns are allowed: "stats.**" matches every descendant, "cosmetics.*" one level.
-- Callback(new, old, segments, key) once per write.
function __index__.OnSet(self: any, target: Path.PathValue, callback: (...any) -> ()): any
	return listen(self, target, callback, false)
end

-- Callback() once a frame however many matching writes landed in it, for a reader that only
-- needs to know something under the path moved.
function __index__.OnSetDeferred(self: any, target: Path.PathValue, callback: () -> ()): any
	return listen(self, target, callback, true)
end

-- Read now, then on every change: the first frame is right and later ones follow.
function __index__.Observe(self: any, target: Path.PathValue, callback: (any) -> ()): any
	task.spawn(callback, Path.GetRaw(self.Public, target))

	return listen(self, target, function(new: any)
		callback(new)
	end, false)
end

return __index__
